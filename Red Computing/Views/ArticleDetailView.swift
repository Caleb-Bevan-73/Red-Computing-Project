// Presents prepared article content and related learning links.
// Compose a readable article from values already prepared by its view model.
// Paragraph layout, semantic headings, related links, and sources belong to this presentation surface.

import SwiftUI

struct ArticleDetailView: View {
    // Presentation model supplying this view with prepared state and user-action methods.
    private let viewModel: ArticleDetailViewModel

    init(article: GuideArticle) {
        viewModel = ArticleDetailViewModel(article: article)
    }

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        // Let content scroll through the available viewport instead of assuming it fits on one screen.
        ScrollView {
            // Arrange these child views vertically; the declared alignment and spacing control their shared
            // layout.
            VStack(alignment: .leading, spacing: 24) {
                PageIntroView(eyebrow: viewModel.article.category, title: viewModel.article.title, subtitle: viewModel.article.summary, icon: viewModel.article.icon)
                // Paragraph positions are stable for this immutable article.
                ForEach(viewModel.linkedParagraphs) { paragraph in
                    LinkedGuideText(content: paragraph.content)
                        .font(.body)
                        .lineSpacing(6)
                        // Preserve the full vertical text measurement while still allowing horizontal
                        // wrapping.
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
                if viewModel.article.id == "cpu-comparisons" {
                    // Use the shared typed guide route so educational links follow the caller’s existing
                    // navigation context.
                    GuideLink(destination: .cpuCatalog) {
                        // Supply readable text and a symbol together; the surrounding label style controls
                        // their presentation.
                        Label("Browse the CPU catalog", systemImage: "list.bullet")
                    }
                    // Apply the chosen control appearance while the enclosing button or link retains its
                    // action.
                    .buttonStyle(WorkshopButtonStyle())
                }
                if let url = viewModel.sourceURL {
                    // Delegate activation of this destination to the URL-opening environment; showing the
                    // link alone does not fetch it.
                    Link(destination: url) {
                        Label("\(viewModel.article.sourceTitle) (External)", systemImage: "arrow.up.right.square")
                    }
                    .buttonStyle(WorkshopButtonStyle())
                }
                Divider()
                // Display native text; its value comes from this composition or the model values passed
                // into it.
                Text("Keep learning").font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                // Build repeated child views from these values; the supplied identity lets SwiftUI
                // associate each child with its data.
                ForEach(viewModel.relatedArticles) { item in
                    ArticleLinkView(article: item)
                }
            }
            // Inset this view at this point in the modifier chain; modifier order affects the resulting
            // layout.
            .padding(24)
            // Apply the declared size and alignment constraints at this point in the view’s modifier chain.
            .frame(maxWidth: 750)
            .frame(maxWidth: .infinity)
        }
        // Keep the native reading viewport separate from translucent bars.
        .padding(.vertical, 16)
        // Set the title exposed by the surrounding navigation container.
        .navigationTitle(viewModel.article.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}
