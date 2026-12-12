// Provides a consistent page introduction with scalable title and supporting text.
// Render the reusable eyebrow, headline, supporting text, and icon used at page introductions.
// Semantic fonts and wrapping allow the same composition to work at different text sizes.

import SwiftUI

struct PageIntroView: View {
    // Short introductory label displayed above the larger page title.
    let eyebrow: String
    // Text used as the visible title or control label for this value.
    let title: String
    // Supporting text displayed below the main heading.
    let subtitle: String
    // System symbol name used to illustrate the associated content or action.
    let icon: String

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        // Arrange these child views vertically; the declared alignment and spacing control their shared
        // layout.
        VStack(alignment: .leading, spacing: 16) {
            // Supply readable text and a symbol together; the surrounding label style controls their
            // presentation.
            Label(eyebrow, systemImage: icon)
                .font(.caption.weight(.bold))
                // Preserve the full vertical text measurement while still allowing horizontal wrapping.
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(WorkshopTheme.accent)
            // Display native text; its value comes from this composition or the model values passed into
            // it.
            Text(title)
                .font(.largeTitle.bold())
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(subtitle)
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(WorkshopTheme.secondaryText)
        }
        // Apply the declared size and alignment constraints at this point in the view’s modifier chain.
        .frame(maxWidth: .infinity, alignment: .leading)
        // Inset this view at this point in the modifier chain; modifier order affects the resulting layout.
        .padding(.vertical, 12)
    }
}
