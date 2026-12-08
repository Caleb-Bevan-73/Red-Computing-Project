// Presents prepared article content and related learning links.

import SwiftUI

struct ArticleDetailView: View {
    private let viewModel: ArticleDetailViewModel

    init(article: GuideArticle) {
        viewModel = ArticleDetailViewModel(article: article)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                PageIntroView(eyebrow: viewModel.article.category, title: viewModel.article.title, subtitle: viewModel.article.summary, icon: viewModel.article.icon)
                // Paragraph positions are stable for this immutable article.
                ForEach(viewModel.paragraphs.enumerated(), id: \.offset) { _, paragraph in
                    Text(paragraph)
                        .font(.body)
                        .lineSpacing(6)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
                if let url = viewModel.sourceURL {
                    Link(destination: url) {
                        Label("\(viewModel.article.sourceTitle) (External)", systemImage: "arrow.up.right.square")
                    }
                    .buttonStyle(WorkshopButtonStyle())
                }
                Divider()
                Text("Keep learning").font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                ForEach(viewModel.relatedArticles) { item in
                    ArticleLinkView(article: item)
                }
            }
            .padding(24)
            .frame(maxWidth: 750)
            .frame(maxWidth: .infinity)
        }
        // Keep the native reading viewport separate from translucent bars.
        .padding(.vertical, 16)
        .navigationTitle(viewModel.article.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}
