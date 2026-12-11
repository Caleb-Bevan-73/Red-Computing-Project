// A compact topic table of contents; full prose appears only after choosing an article.

import SwiftUI

struct LearningTopicView: View {
    private let viewModel: LearningTopicViewModel

    init(topic: GuideTopic) {
        viewModel = LearningTopicViewModel(topic: topic)
    }

    var body: some View {
        List {
            ForEach(viewModel.subsections) { section in
                Section(section.id) {
                    ForEach(section.articles) { article in
                        GuideLink(destination: GuideDestination(id: article.id)) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(article.title).font(.headline)
                                Text(article.summary).font(.subheadline).foregroundStyle(WorkshopTheme.secondaryText)
                            }
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(minHeight: 44, alignment: .leading)
                        }
                    }
                }
            }
        }
        .navigationTitle(viewModel.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Reserve the full reading width at accessibility sizes instead of shrinking a long topic name.
struct LearningTopicLabel: View {
    let title: String
    let count: Int
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                Text(count == 1 ? "1 article" : "\(count) articles").font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(WorkshopTheme.secondaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !dynamicTypeSize.isAccessibilitySize {
                Image(systemName: "chevron.right").accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        // Reduce decorative inset at accessibility sizes to leave more text width;
        // the text keeps its semantic style and can grow vertically.
        .workshopCard(padding: dynamicTypeSize.isAccessibilitySize ? 12 : 20)
    }
}
