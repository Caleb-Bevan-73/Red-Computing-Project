// Uses native attributed links; navigation stays in the current task's stack.
// Display prepared attributed guide text and route recognized internal glossary links.
// External references retain the system URL action; invalid internal guide links are discarded.

import SwiftUI

extension EnvironmentValues {
    @Entry var guideNavigation: WorkspaceNavigationViewModel? = nil
}

struct LinkedGuideText: View {
    private let content: AttributedString
    // Retain this observable presentation model across SwiftUI body evaluations.
    @State private var viewModel = InlineGuideViewModel()
    // Read tracks path from the environment supplied by the surrounding view hierarchy.
    @Environment(\.tracksGuideNavigation) private var tracksPath
    // Read navigation from the environment supplied by the surrounding view hierarchy.
    @Environment(\.guideNavigation) private var navigation

    // Prepare attributed content or accept an existing prepared value while keeping internal routing local
    // to the caller.
    init(_ text: String, excluding articleID: String? = nil) {
        content = GuideGlossary.linkedText(text, excluding: articleID)
    }

    // Prepare attributed content or accept an existing prepared value while keeping internal routing local
    // to the caller.
    init(content: AttributedString) {
        self.content = content
    }

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        // Create bindings to properties of the existing observable reference without creating another model
        // instance.
        @Bindable var viewModel = viewModel
        // Display native text; its value comes from this composition or the model values passed into it.
        Text(content)
            // Apply the declared size and alignment constraints at this point in the view’s modifier chain.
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
            // Describe how a destination is rendered within the current navigation hierarchy.
            .navigationDestination(item: $viewModel.destination) { destination in
                GuideDestinationView(destination: destination)
            }
    }
}
