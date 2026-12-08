// Coordinates welcome, tour, and build guidance using actual workspace operation outcomes.

import Foundation
import Observation

@MainActor
@Observable
final class OnboardingViewModel {
    private let settings: any OnboardingProgressStoring
    let workspace: MyBuildsViewModel
    let lessons: [BuildLesson]
    private(set) var progress: OnboardingProgress
    private(set) var presentation: OnboardingPresentation?
    private(set) var pageIndex = 0
    private(set) var guideActive = false
    private(set) var completedBuild: SavedBuild?
    private(set) var settingsError: String?
    private var externalPresentationActive = false
    private var inspectedKinds: Set<PartKind> = []
    private var evaluated = false
    private var awaitingNewBuild = false
    private var submitNewAfterDismiss = false
    private var lastOperationID: UUID?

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
    func didInspect(_ kind: PartKind) {
        guard guideActive, lesson == .inspect, workspace.catalogParts.contains(where: { $0.kind == kind }) else { return }
        if workspace.selectedParts.isEmpty || workspace.selectedParts.contains(where: { $0.kind != kind }) {
            inspectedKinds.insert(kind)
        }
    }
    func advanceLesson() { if canAdvanceLesson { moveLesson(1) } }

    var canResume: Bool { progress.lesson != nil }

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

    func showTour(includeWelcome: Bool = false) {
        guard canPresent, !guideActive else { return }
        completedBuild = nil
        pageIndex = 0
        presentation = includeWelcome ? .welcome : .tour
    }

    func finishWelcome() {
        guard presentation == .welcome else { return }
        pageIndex = 0
        presentation = .tour
    }

    func setExternalPresentationActive(_ active: Bool) {
        externalPresentationActive = active
        if active { interruptPresentation() }
    }

    private func interruptPresentation() {
        submitNewAfterDismiss = false
        awaitingNewBuild = false
        presentation = nil
    }

    func movePage(_ delta: Int) {
        guard presentation == .tour else { return }
        pageIndex = min(max(pageIndex + delta, 0), OnboardingPage.pages.count - 1)
    }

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

    func requestGuide() {
        guard canPresent else { return }
        if presentation == .tour { progress.introduction = .viewed }
        awaitingNewBuild = false
        submitNewAfterDismiss = false
        completedBuild = nil
        presentation = .chooseDraft
        persist()
    }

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

    func startNewBuild() {
        guard canPresent else { return }
        lastOperationID = workspace.buildOperation?.id
        awaitingNewBuild = true
        // Close the chooser to let the editor's normal confirmation/naming UI take priority.
        presentation = nil
        submitNewAfterDismiss = true
    }

    func presentationDidDismiss() {
        // Wait for the chooser sheet to finish dismissing before opening the editor's
        // normal unsaved-changes or naming UI. Consume the flag so dismissal cannot submit twice.
        guard submitNewAfterDismiss else { return }
        submitNewAfterDismiss = false
        guard canPresent else { awaitingNewBuild = false; return }
        workspace.newBuild()
    }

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

    func moveLesson(_ delta: Int) {
        guard let lesson, let index = lessons.firstIndex(of: lesson) else { return }
        // Skipping the save instruction exits unfinished; it never manufactures success.
        if index + delta >= lessons.count { exitGuide(); return }
        progress.lesson = lessons[max(0, index + delta)]
        persist()
    }

    func exitGuide() {
        guideActive = false
        awaitingNewBuild = false
        submitNewAfterDismiss = false
        persist()
    }

    func resumeGuide() {
        guard canResume else { requestGuide(); return }
        continueDraft(resume: true)
    }

    func dismissCompletion() { completedBuild = nil }

    private func persist() {
        do { try settings.save(progress); settingsError = nil }
        catch { settingsError = "Getting Started progress could not be kept. Your build uses its normal storage. You can continue using the app." }
    }
}
