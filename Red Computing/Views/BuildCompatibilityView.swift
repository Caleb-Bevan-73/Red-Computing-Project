// Displays the workspace's compatibility findings and their associated learning resources.
// Display the prepared compatibility findings for the current build.
// Rows show model-provided status and wording rather than deciding hardware compatibility in the view.

import SwiftUI

struct BuildCompatibilityView: View {
    // Prepared compatibility findings supplied to this option or view.
    let checks: [CompatibilityCheck]
    // Optional section target used to coordinate editor navigation and focus.
    let sectionFocus: AccessibilityFocusState<BuildSection?>.Binding

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        // Arrange these child views vertically; the declared alignment and spacing control their shared
        // layout.
        VStack(alignment: .leading, spacing: 16) {
            BuildSectionHeading(section: .compatibility, focus: sectionFocus)
            // Display native text; its value comes from this composition or the model values passed into
            // it.
            Text("Checks cover documented parts and installation assumptions. Unknown does not mean compatible.")
                .font(.subheadline).foregroundStyle(WorkshopTheme.secondaryText)
            // Build repeated child views from these values; the supplied identity lets SwiftUI associate
            // each child with its data.
            ForEach(checks) { check in
                CompatibilityCheckView(check: check)
            }
        }
        // Apply the shared card surface and spacing without moving presentation or domain logic into the
        // style.
        .workshopCard()
    }
}
