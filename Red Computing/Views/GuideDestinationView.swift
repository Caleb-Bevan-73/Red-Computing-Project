// Resolves typed guide destinations and shows a clear fallback when an article is unavailable.

import SwiftUI

extension EnvironmentValues {
    // A stable value selects native link style, not a shared mutable router.
    @Entry var tracksGuideNavigation = false
}

/// One resolver/renderer for contextual and explicitly tracked guide navigation.
/// A removed ID leaves native Back available and never substitutes another guide.
struct GuideDestinationView: View {
    let destination: GuideDestination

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
            ContentUnavailableView("Guide Unavailable", systemImage: "book.closed",
                                   description: Text("This guide is no longer available. Go back to continue your task."))
                .navigationTitle("Guide Unavailable")
                .accessibilityIdentifier("unavailableGuide")
        }
    }
}

struct GuideLink<LabelContent: View>: View {
    let destination: GuideDestination
    private let label: LabelContent
    @Environment(\.tracksGuideNavigation) private var tracksPath

    init(destination: GuideDestination, @ViewBuilder label: () -> LabelContent) {
        self.destination = destination
        // Store the view value rather than retaining a builder's captured state.
        self.label = label()
    }

    var body: some View {
        // Value links participate in Compare's explicit path, allowing its shortcut
        // to return to the comparison surface. Other stacks retain native local destinations.
        if tracksPath {
            NavigationLink(value: destination) { label }
        } else {
            NavigationLink { GuideDestinationView(destination: destination) } label: { label }
        }
    }
}
