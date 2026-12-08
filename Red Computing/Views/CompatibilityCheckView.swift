// Renders a compatibility finding with both a status symbol and readable explanation.

import SwiftUI

struct CompatibilityCheckView: View {
    let check: CompatibilityCheck

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(check.status.rawValue, systemImage: check.status == .incompatible ? "xmark.octagon" :
                    check.status == .compatible ? "checkmark.circle" :
                    check.status == .conditional ? "exclamationmark.triangle" : "questionmark.circle")
                .font(.subheadline.bold())
                .foregroundStyle(check.status == .incompatible ? WorkshopTheme.accent : Color.primary)
            Text(check.message).font(.subheadline).foregroundStyle(WorkshopTheme.secondaryText)
        }
        .accessibilityElement(children: .combine)
    }
}
