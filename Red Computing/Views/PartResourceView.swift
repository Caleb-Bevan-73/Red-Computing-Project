// Displays contextual learning and the support reference prepared for the selected part.
// Display the educational and support destinations prepared for a selected part.
// Link availability follows the resource view model rather than guessed web addresses.

import SwiftUI

struct PartResourceView: View {
    // Presentation model supplying this view with prepared state and user-action methods.
    private let viewModel: PartResourceViewModel

    init(part: Part) {
        viewModel = PartResourceViewModel(part: part)
    }

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        // Arrange these child views vertically; the declared alignment and spacing control their shared
        // layout.
        VStack(alignment: .leading, spacing: 12) {
            // Display native text; its value comes from this composition or the model values passed into
            // it.
            Text(viewModel.part.detail).font(.caption).foregroundStyle(WorkshopTheme.secondaryText)
            Text(viewModel.part.name).font(.headline)
                .accessibilityAddTraits(.isHeader)
            Text(viewModel.part.technology).font(.subheadline).foregroundStyle(WorkshopTheme.secondaryText)
            if let url = viewModel.cpuSupportURL {
                // Delegate activation of this destination to the URL-opening environment; showing the link
                // alone does not fetch it.
                Link(destination: url) {
                    // Supply readable text and a symbol together; the surrounding label style controls
                    // their presentation.
                    Label("Exact CPU Support and BIOS List (External)", systemImage: "arrow.up.right.square")
                        .font(.subheadline)
                        // Preserve the full vertical text measurement while still allowing horizontal
                        // wrapping.
                        .fixedSize(horizontal: false, vertical: true)
                        // Apply the declared size and alignment constraints at this point in the view’s
                        // modifier chain.
                        .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                // Supply an explicit human-readable name for assistive technologies.
                .accessibilityLabel("Exact CPU support and BIOS list for \(viewModel.part.name), external resource")
            }
            // Use the shared typed guide route so educational links follow the caller’s existing navigation
            // context.
            GuideLink(destination: GuideDestination(id: viewModel.guideArticle.id)) {
                Label(viewModel.guideTitle, systemImage: "book")
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("\(viewModel.guideTitle) for \(viewModel.part.name)")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // Apply the shared card surface and spacing without moving presentation or domain logic into the
        // style.
        .workshopCard()
    }
}
