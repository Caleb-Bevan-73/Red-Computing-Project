// Provides reusable guide links for either bound presentation or a navigation destination.

import SwiftUI

struct ArticleLinkView: View {
    let article: GuideArticle
    var presentation: Binding<Bool>? = nil
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            // Editor links use the parent's guarded destination binding. Other contexts
            // use the normal guide link so their own navigation stack owns Back history.
            if let presentation {
                Button { presentation.wrappedValue = true } label: { linkLabel }
                    .navigationDestination(isPresented: presentation) {
                        GuideDestinationView(destination: GuideDestination(id: article.id))
                    }
            } else {
                GuideLink(destination: GuideDestination(id: article.id)) { linkLabel }
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isHeader)
    }

    private var linkLabel: some View {
        HStack(alignment: .top, spacing: 16) {
            if !dynamicTypeSize.isAccessibilitySize {
                Image(systemName: article.icon)
                    .font(.title2).foregroundStyle(WorkshopTheme.accent)
                    .frame(width: 32)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(article.category).font(.caption.bold()).fixedSize(horizontal: false, vertical: true).foregroundStyle(WorkshopTheme.secondaryText)
                Text(article.title).font(.headline).fixedSize(horizontal: false, vertical: true).foregroundStyle(.primary)
                Text(article.summary).font(.subheadline).fixedSize(horizontal: false, vertical: true).foregroundStyle(WorkshopTheme.secondaryText)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .workshopCard()
    }
}
