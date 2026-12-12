// Provides reusable guide links for either bound presentation or a navigation destination.
// Render the same article destination with a label appropriate to its placement.
// The destination remains the article's identity; layout can adapt to larger text sizes.

import SwiftUI

struct ArticleLinkView: View {
    let article: GuideArticle
    var presentation: Binding<Bool>? = nil
    // System text-size preference used to choose an accessible layout.
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        Group {
            // Editor links use the parent's guarded destination binding. Other contexts
            // use the normal guide link so their own navigation stack owns Back history.
            if let presentation {
                // Keep the activation closure separate from the label: constructing the view does not run
                // the action.
                Button { presentation.wrappedValue = true } label: { linkLabel }
                    // Describe how a destination is rendered within the current navigation hierarchy.
                    .navigationDestination(isPresented: presentation) {
                        GuideDestinationView(destination: GuideDestination(id: article.id))
                    }
            } else {
                // Use the shared typed guide route so educational links follow the caller’s existing
                // navigation context.
                GuideLink(destination: GuideDestination(id: article.id)) { linkLabel }
            }
        }
        // Apply the chosen control appearance while the enclosing button or link retains its action.
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isHeader)
    }

    private var linkLabel: some View {
        // Arrange these controls or labels horizontally, using the declared spacing and alignment.
        HStack(alignment: .top, spacing: 16) {
            if !dynamicTypeSize.isAccessibilitySize {
                Image(systemName: article.icon)
                    .font(.title2).foregroundStyle(WorkshopTheme.accent)
                    // Apply the declared size and alignment constraints at this point in the view’s
                    // modifier chain.
                    .frame(width: 32)
                    .accessibilityHidden(true)
            }
            // Arrange these child views vertically; the declared alignment and spacing control their shared
            // layout.
            VStack(alignment: .leading, spacing: 6) {
                // Display native text; its value comes from this composition or the model values passed
                // into it.
                Text(article.category).font(.caption.bold()).fixedSize(horizontal: false, vertical: true).foregroundStyle(WorkshopTheme.secondaryText)
                Text(article.title).font(.headline).fixedSize(horizontal: false, vertical: true).foregroundStyle(.primary)
                Text(article.summary).font(.subheadline).fixedSize(horizontal: false, vertical: true).foregroundStyle(WorkshopTheme.secondaryText)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        // Apply the shared card surface and spacing without moving presentation or domain logic into the
        // style.
        .workshopCard()
    }
}
