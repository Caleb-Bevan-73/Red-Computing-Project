import SwiftUI

struct ArticleLinkView: View {
    let article: GuideArticle
    var presentation: Binding<Bool>? = nil
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if let presentation {
                Button { presentation.wrappedValue = true } label: { linkLabel }
                    .navigationDestination(isPresented: presentation) {
                        ArticleDetailView(article: article)
                    }
            } else {
                NavigationLink { ArticleDetailView(article: article) } label: { linkLabel }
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
            if !dynamicTypeSize.isAccessibilitySize {
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(WorkshopTheme.secondaryText)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .workshopCard()
    }
}
