// Uses native attributed links; navigation stays in the current task's stack.

import SwiftUI

extension EnvironmentValues {
    @Entry var guideNavigation: WorkspaceNavigationViewModel? = nil
}

struct LinkedGuideText: View {
    private let content: AttributedString
    @State private var viewModel = InlineGuideViewModel()
    @Environment(\.tracksGuideNavigation) private var tracksPath
    @Environment(\.guideNavigation) private var navigation

    init(_ text: String, excluding articleID: String? = nil) {
        content = GuideGlossary.linkedText(text, excluding: articleID)
    }

    init(content: AttributedString) {
        self.content = content
    }

    var body: some View {
        @Bindable var viewModel = viewModel
        Text(content)
            .frame(minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
            .environment(\.openURL, OpenURLAction { url in
                // External references retain the system's normal URL action. Internal glossary
                // links are consumed locally, avoiding an attempt to launch their private scheme.
                guard url.scheme == "red-guide" else { return .systemAction }
                if tracksPath, let navigation, let destination = GuideGlossary.destination(for: url) {
                    // Compare's nested guide links must extend its tracked path, so the existing
                    // cross-tab shortcut can later clear the entire chain of article/detail destinations.
                    navigation.comparisonPath.append(destination)
                    return .handled
                }
                // Other stacks use this view's local destination. A malformed or removed
                // internal link is discarded rather than delegated to the operating system.
                return viewModel.open(url) ? .handled : .discarded
            })
            .navigationDestination(item: $viewModel.destination) { destination in
                GuideDestinationView(destination: destination)
            }
    }
}
