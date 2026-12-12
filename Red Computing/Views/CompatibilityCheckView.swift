// Renders a compatibility finding with both a status symbol and readable explanation.
// Render one model-produced finding with a readable status label and message.
// The model supplies the severity; the row supplies only visual and accessibility presentation.

import SwiftUI

struct CompatibilityCheckView: View {
    let check: CompatibilityCheck

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        // Arrange these child views vertically; the declared alignment and spacing control their shared
        // layout.
        VStack(alignment: .leading, spacing: 4) {
            // Supply readable text and a symbol together; the surrounding label style controls their
            // presentation.
            Label(check.status.rawValue, systemImage: check.status == .incompatible ? "xmark.octagon" :
                    check.status == .compatible ? "checkmark.circle" :
                    check.status == .conditional ? "exclamationmark.triangle" : "questionmark.circle")
                .font(.subheadline.bold())
                .foregroundStyle(check.status == .incompatible ? WorkshopTheme.accent : Color.primary)
            // Display native text; its value comes from this composition or the model values passed into
            // it.
            Text(check.message).font(.subheadline).foregroundStyle(WorkshopTheme.secondaryText)
        }
        .accessibilityElement(children: .combine)
    }
}
