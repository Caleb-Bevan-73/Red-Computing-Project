// Defines introduction preferences and milestones for guidance through the real build editor.
// Describe introduction pages, lesson steps, and progress values independently of views.
// The view model decides when these values should produce a presentation.

import Foundation

nonisolated enum OnboardingPresentation: String { case welcome, tour, chooseDraft }

nonisolated enum IntroductionDisposition: String, Codable { case unseen, offered, skipped, viewed, returning }
nonisolated enum BuildLesson: String, Codable, CaseIterable, Identifiable {
    case select, inspect, understand, save
    // Identifies this value within its owning collection or stored snapshot.
    var id: String { rawValue }
    // Text used as the visible title or control label for this value.
    var title: String {
        switch self {
        case .select: String(localized: "Choose a component")
        case .inspect: String(localized: "Inspect a related component")
        case .understand: String(localized: "Read the checks")
        case .save: String(localized: "Give your build a name")
        }
    }
    var explanation: String {
        switch self {
        case .select: String(localized: "Open a category below and make a real selection. CPU or motherboard is a useful platform starting point; any order works. Nothing is preselected for you.")
        case .inspect: String(localized: "Open another available category. Read an option’s specifications and checks before selecting it. You can inspect without making a selection.")
        case .understand: String(localized: "Review Build Compatibility below. Compatible checks apply only to the stated rule. Conditional needs attention, unknown needs verification, and incompatible choices cannot be selected. Case fit, cooling and other manual checks still matter.")
        case .save: String(localized: "Use the normal Save controls below. Draft changes and named snapshots are separate. A partial build is fine. Guidance finishes only when a named snapshot is successfully kept on this device.")
        }
    }
    // Return the lesson steps applicable to the current component categories instead of assuming every
    // category exists.
    static func available(catalog: [Part]) -> [Self] {
        let kinds = Set(catalog.map(\.kind))
        // Keep the declared lesson order while omitting steps the catalog cannot
        // support. Inspecting a related category requires more than one available kind.
        return allCases.filter { lesson in
            switch lesson {
            case .select: !kinds.isEmpty
            case .inspect: kinds.count > 1
            case .understand, .save: true
            }
        }
    }
}

nonisolated struct OnboardingProgress: Codable, Equatable {
    // Content revision is independent of app/product versions. Existing dispositions survive updates.
    var contentVersion = 1
    // Recorded introduction disposition, separate from whether any build data exists.
    var introduction: IntroductionDisposition = .unseen
    var lesson: BuildLesson?
    // Last successfully guided snapshot; a nonnil lesson represents unfinished current guidance.
    var guidedBuildID: UUID?
}

nonisolated struct OnboardingVideo {
    // Resource reference supplied by the model rather than a URL guessed by a view.
    let resource: String
    // Width-to-height ratio used to reserve the media presentation area.
    let aspectRatio: Double
}

nonisolated struct OnboardingPage: Identifiable {
    // Identifies this value within its owning collection or stored snapshot.
    let id: String
    // Text used as the visible title or control label for this value.
    let title: String
    let text: String
    let image: String
    // Human-readable alternative text for the onboarding image.
    let imageDescription: String
    var video: OnboardingVideo?

    static let pages: [Self] = [
        .init(id: "components", title: String(localized: "Your parts. Your decisions."),
              text: String(localized: "My Builds is your workspace. Open a component category, inspect its details and checks, then select a product. The guide uses these same controls."),
              image: "TourComponents", imageDescription: String(localized: "The processor browser shows a catalog product and its contextual compatibility guide."), video: OnboardingVideo(resource: "TourSelection", aspectRatio: 592.0 / 1280)),
        .init(id: "snapshots", title: String(localized: "A draft is a work in progress."),
              text: String(localized: "Component edits update your working draft. Save keeps a named snapshot; Save updates the active named build, while Save as New makes an independent copy. New Build and opening saved work protect unsaved changes."),
              image: "TourSaved", imageDescription: String(localized: "My Builds shows a named build, its saved status, and the normal Save, Save as New and New Build controls.")),
        .init(id: "checks", title: String(localized: "Understand what a check means."),
              text: String(localized: "Compatible: the stated rule passes. Conditional: check the stated requirement. Unknown: more information is needed. Incompatible: the stated combination conflicts. These checks do not certify a physically complete PC; verify fit, cooling and manufacturer requirements."),
              image: "TourChecks", imageDescription: String(localized: "The real component browser shows unknown compatibility checks with their explanations and a selected product.")),
        .init(id: "compare", title: String(localized: "Compare with context."),
              text: String(localized: "Compare presents measured results and explicitly labeled estimates in separate studies. Installable desktop CPUs and separate desktop GPUs are also available in My Builds; laptop, integrated/soldered and grouped records remain comparison-only. Highlighting a chart item does not change your build. Check each workload, unit and source limitation before making a purchasing decision."),
              image: "TourCompare", imageDescription: String(localized: "The real GPU comparison chart highlights a benchmark entry and its resolution-specific frame-rate result.")),
        .init(id: "learn", title: String(localized: "Keep learning as you build."),
              text: String(localized: "Learn explains compatibility and performance concepts. My Builds shows selected component details, contextual guides and available CPU support references. Check original specifications before buying. Getting Started lives in Learn whenever you want to return."),
              image: "TourLearn", imageDescription: String(localized: "The real Learn library contains guides about compatibility, benchmarks and pre-purchase checks."))
    ]
}
