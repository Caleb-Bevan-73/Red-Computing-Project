// Coordinates welcome, tour, and build guidance using actual workspace operation outcomes.
// Coordinate introduction eligibility, page progress, guided lessons, and completion feedback.
// Existing build work and competing presentations constrain when a new lesson may start.

import Foundation
import Observation

// Observation makes properties read by a view participate in its automatic UI updates.
@MainActor
@Observable
final class OnboardingViewModel {
    private let settings: any OnboardingProgressStoring
    let workspace: MyBuildsViewModel
    let lessons: [BuildLesson]
    private(set) var progress: OnboardingProgress
    private(set) var presentation: OnboardingPresentation?
    // Current position within the introduction page sequence.
    private(set) var pageIndex = 0
    // Whether the guided lesson is currently shown independently of welcome-page presentation.
    private(set) var guideActive = false
    // Saved-build result used by the explicit guided-completion presentation.
    private(set) var completedBuild: SavedBuild?
    // Progress-storage failure exposed without treating an unsuccessful write as persisted progress.
    private(set) var settingsError: String?
    // Whether another presentation currently prevents onboarding from taking over.
    private var externalPresentationActive = false
    // Component categories already inspected during the current guided lesson.
    private var inspectedKinds: Set<PartKind> = []
    // Prevents repeatedly applying initial introduction-eligibility logic.
    private var evaluated = false
    // Whether the guide is awaiting the result of its requested new-build operation.
    private var awaitingNewBuild = false
    private var submitNewAfterDismiss = false
    // Identity of the last consumed build outcome, avoiding duplicate completion handling.
    private var lastOperationID: UUID?

    // Inject progress storage and the workspace, then use available component categories to prepare guided
    // steps.
    init(workspace: MyBuildsViewModel, settings: any OnboardingProgressStoring) {
        self.workspace = workspace
        self.settings = settings
        lessons = BuildLesson.available(catalog: workspace.catalogParts)
        progress = settings.load()
    }

    var isPresented: Bool {
        get { presentation != nil }
        set { if !newValue { explore() } }
    }

    var lesson: BuildLesson? { guideActive ? progress.lesson : nil }
    var canPresent: Bool {
        !externalPresentationActive && workspace.storageAvailable && !workspace.isCommitting
            && !workspace.showingNamePrompt && !workspace.showingUnsavedChanges
            && !workspace.showingRecovery && !workspace.showingBackupConfirmation
    }
    var hasExistingWork: Bool {
        workspace.configuration != BuildConfiguration() || !workspace.savedBuilds.isEmpty || workspace.activeBuildID != nil
    }
    var canAdvanceLesson: Bool {
        switch lesson {
        case .select: !workspace.selectedParts.isEmpty
        // Inspection should explore beyond an already selected category. With a
        // selection present, require an inspected category different from at least one selected part.
        case .inspect: inspectedKinds.contains { kind in
            workspace.selectedParts.isEmpty || workspace.selectedParts.contains { $0.kind != kind }
        }
        case .understand: true
        case .save, nil: false
        }
    }
    // Record a component interaction only when it belongs to the guided flow being tracked.
    func didInspect(_ kind: PartKind) {
        guard guideActive, lesson == .inspect, workspace.catalogParts.contains(where: { $0.kind == kind }) else { return }
        if workspace.selectedParts.isEmpty || workspace.selectedParts.contains(where: { $0.kind != kind }) {
            inspectedKinds.insert(kind)
        }
    }
    // Request the next lesson step through the same validation used by other lesson transitions.
    func advanceLesson() { if canAdvanceLesson { moveLesson(1) } }

    var canResume: Bool { progress.lesson != nil }

    // Decide initial introduction eligibility once, using explicit installation and stored-progress
    // evidence.
    func evaluateEligibility() {
        guard !evaluated, workspace.availability != .loading else { return }
        // Evaluate automatic welcome once after storage finishes loading. A later
        // view refresh must not reopen a welcome that the user has already dismissed.
        evaluated = true
        guard progress.introduction == .unseen else { return }
        guard workspace.isNewInstallation, !hasExistingWork, canPresent, workspace.errorMessage == nil else {
            progress.introduction = .returning
            persist()
            return
        }
        // Mark offered before displaying so interruption never forces branding to replay.
        progress.introduction = .offered
        persist()
        presentation = .welcome
    }

    // Request tour presentation only when current workspace/presentation conditions allow it.
    func showTour(includeWelcome: Bool = false) {
        guard canPresent, !guideActive else { return }
        completedBuild = nil
        pageIndex = 0
        presentation = includeWelcome ? .welcome : .tour
    }

    // Move from the active welcome to the first tour page; this method does not itself persist an
    // introduction disposition.
    func finishWelcome() {
        guard presentation == .welcome else { return }
        pageIndex = 0
        presentation = .tour
    }

    // Prevent onboarding from competing with an active import or other higher-priority presentation.
    func setExternalPresentationActive(_ active: Bool) {
        externalPresentationActive = active
        if active { interruptPresentation() }
    }

    // End the current onboarding presentation while preserving the progress needed for an explicit resume.
    private func interruptPresentation() {
        submitNewAfterDismiss = false
        awaitingNewBuild = false
        presentation = nil
    }

    // Move within the supported introduction-page range and preserve the progression policy in the view
    // model.
    func movePage(_ delta: Int) {
        guard presentation == .tour else { return }
        pageIndex = min(max(pageIndex + delta, 0), OnboardingPage.pages.count - 1)
    }

    // Finish the introduction path and leave ordinary app exploration under the user's control.
    func explore() {
        if presentation == .tour || presentation == .welcome {
            if presentation == .tour && pageIndex == OnboardingPage.pages.count - 1 {
                progress.introduction = .viewed
            } else if progress.introduction != .viewed {
                progress.introduction = .skipped
            }
            persist()
        }
        presentation = nil
    }

    // Request a guided build without discarding existing work or bypassing the workspace's own protections.
    func requestGuide() {
        guard canPresent else { return }
        if presentation == .tour { progress.introduction = .viewed }
        awaitingNewBuild = false
        submitNewAfterDismiss = false
        completedBuild = nil
        presentation = .chooseDraft
        persist()
    }

    // Continue the current editable workspace rather than create a separate hidden guided configuration.
    func continueDraft(resume: Bool = false) {
        guard canPresent else { return }
        awaitingNewBuild = false
        submitNewAfterDismiss = false
        // Ignore operations that happened before this guidance session began;
        // only a new committed operation should advance or complete the current session.
        lastOperationID = workspace.buildOperation?.id
        if !resume || progress.lesson.map({ lessons.contains($0) }) != true { progress.lesson = lessons.first }
        guideActive = true
        inspectedKinds = []
        presentation = nil
        persist()
    }

    // Ask the workspace to create a build through its normal unsaved-work and commit workflow.
    func startNewBuild() {
        guard canPresent else { return }
        lastOperationID = workspace.buildOperation?.id
        awaitingNewBuild = true
        // Close the chooser to let the editor's normal confirmation/naming UI take priority.
        presentation = nil
        submitNewAfterDismiss = true
    }

    // Submit deferred navigation only after the current onboarding presentation has actually dismissed.
    func presentationDidDismiss() {
        // Wait for the chooser sheet to finish dismissing before opening the editor's
        // normal unsaved-changes or naming UI. Consume the flag so dismissal cannot submit twice.
        guard submitNewAfterDismiss else { return }
        submitNewAfterDismiss = false
        guard canPresent else { awaitingNewBuild = false; return }
        workspace.newBuild()
    }

    // Handle each identified workspace outcome once, distinguishing saved success from failure or
    // cancellation.
    func consumeBuildOperation() {
        // SwiftUI may notify more than once while state changes. Consume each operation
        // identity once; a repeated observation must not restart guidance or completion.
        guard let operation = workspace.buildOperation, operation.id != lastOperationID else { return }
        lastOperationID = operation.id
        if operation.outcome == .canceled || operation.outcome == .failed { awaitingNewBuild = false; return }
        if awaitingNewBuild, operation.outcome == .openedNew {
            awaitingNewBuild = false
            progress.lesson = lessons.first
            guideActive = true
            inspectedKinds = []
            persist()
            return
        }
        // A save click or an unrelated saved build is insufficient. Completion requires
        // a committed snapshot that still matches this draft and exists in saved builds.
        guard guideActive, lesson == .save,
              case .saved(let saved) = operation.outcome,
              saved.configuration == workspace.configuration,
              workspace.savedBuilds.contains(saved) else { return }
        guideActive = false
        completedBuild = saved
        progress.guidedBuildID = saved.id
        progress.lesson = nil
        persist()
    }

    // Advance only to a supported guided step and persist the resulting progress.
    func moveLesson(_ delta: Int) {
        guard let lesson, let index = lessons.firstIndex(of: lesson) else { return }
        // Skipping the save instruction exits unfinished; it never manufactures success.
        if index + delta >= lessons.count { exitGuide(); return }
        progress.lesson = lessons[max(0, index + delta)]
        persist()
    }

    // Leave the guided interface while retaining its recorded progress for an explicit later resume.
    func exitGuide() {
        guideActive = false
        awaitingNewBuild = false
        submitNewAfterDismiss = false
        persist()
    }

    // Resume the recorded lesson only when the current app and workspace state permit it.
    func resumeGuide() {
        guard canResume else { requestGuide(); return }
        continueDraft(resume: true)
    }

    // Close the guided completion feedback without changing the saved build it describes.
    func dismissCompletion() { completedBuild = nil }

    // Write progress through the injected settings store and expose failures without claiming persistence
    // succeeded.
    private func persist() {
        do { try settings.save(progress); settingsError = nil }
        catch { settingsError = "Getting Started progress could not be kept. Your build uses its normal storage. You can continue using the app." }
    }
}
