// Resolves typed guide destinations and shows a clear fallback when an article is unavailable.
// Resolve a typed guide destination inside the caller's current navigation hierarchy.
// The navigation environment controls whether links participate in tracked guide paths.

import SwiftUI

extension EnvironmentValues {
    // A stable value selects native link style, not a shared mutable router.
    @Entry var tracksGuideNavigation = false
}

/// One resolver/renderer for contextual and explicitly tracked guide navigation.
/// A removed ID leaves native Back available and never substitutes another guide.
struct GuideDestinationView: View {
    let destination: GuideDestination

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        if destination == .gpuLearning {
            GPULearningView()
        } else if destination == .gpuCatalog {
            GPULearnCatalogView()
        } else if destination == .cpuCatalog {
            CPUCatalogView()
        } else if let reference = destination.cpuReference {
            CPURecordDestinationView(reference: reference)
        } else if let article = ArticleDetailViewModel.resolve(destination) {
            ArticleDetailView(article: article)
        } else {
            // Explain the unavailable or empty state explicitly instead of leaving a silently blank content
            // area.
            ContentUnavailableView("Guide Unavailable", systemImage: "book.closed",
                                   description: Text("This guide is no longer available. Go back to continue your task."))
                // Set the title exposed by the surrounding navigation container.
                .navigationTitle("Guide Unavailable")
                // Expose a stable automation identifier; this is separate from the user-facing VoiceOver
                // label.
                .accessibilityIdentifier("unavailableGuide")
        }
    }
}

struct GuideLink<LabelContent: View>: View {
    let destination: GuideDestination
    private let label: LabelContent
    // Read tracks path from the environment supplied by the surrounding view hierarchy.
    @Environment(\.tracksGuideNavigation) private var tracksPath

    // Retain the typed destination and label content supplied by the caller.
    init(destination: GuideDestination, @ViewBuilder label: () -> LabelContent) {
        self.destination = destination
        // Store the view value rather than retaining a builder's captured state.
        self.label = label()
    }

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        // Value links participate in Compare's explicit path, allowing its shortcut
        // to return to the comparison surface. Other stacks retain native local destinations.
        if tracksPath {
            // Push the declared destination through the surrounding navigation stack when this link is
            // activated.
            NavigationLink(value: destination) { label }
        } else {
            NavigationLink { GuideDestinationView(destination: destination) } label: { label }
        }
    }
}
