// Applies consistent workshop card styling while keeping content and behavior in the calling view.
// Apply the reusable card surface, spacing, and rounded shape to view content.
// Keeping this styling in one modifier makes different feature screens visually consistent.

import SwiftUI

struct WorkshopCardModifier: ViewModifier {
    // Callers can reserve more reading width in compact or large-text layouts
    // without replacing the shared card shape, background, and border.
    var contentPadding: CGFloat = 20
    // Wrap the caller's content in the shared card treatment without changing the content's data
    // dependencies.
    func body(content: Content) -> some View {
        content
            .padding(contentPadding)
            .background(WorkshopTheme.cardBackground, in: RoundedRectangle(cornerRadius: 20))
            .overlay {
                RoundedRectangle(cornerRadius: 20)
                    .strokeBorder(.primary.opacity(0.09), lineWidth: 1)
            }
    }
}

extension View {
    // Expose the reusable card modifier as a concise view-composition helper.
    func workshopCard(padding: CGFloat = 20) -> some View {
        modifier(WorkshopCardModifier(contentPadding: padding))
    }
}
