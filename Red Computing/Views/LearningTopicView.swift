// A compact topic table of contents; full prose appears only after choosing an article.
// Render a prepared topic's subsections and article links.
// Topic labels adapt their arrangement for larger text without changing destination identity.

import SwiftUI

struct LearningTopicView: View {
    // Presentation model supplying this view with prepared state and user-action methods.
    private let viewModel: LearningTopicViewModel

    init(topic: GuideTopic) {
        viewModel = LearningTopicViewModel(topic: topic)
    }

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        List {
            // Build repeated child views from these values; the supplied identity lets SwiftUI associate
            // each child with its data.
            ForEach(viewModel.subsections) { section in
                // Group the following content under one semantic or list section.
                Section(section.id) {
                    ForEach(section.articles) { article in
                        // Use the shared typed guide route so educational links follow the caller’s
                        // existing navigation context.
                        GuideLink(destination: GuideDestination(id: article.id)) {
                            // Arrange these child views vertically; the declared alignment and spacing
                            // control their shared layout.
                            VStack(alignment: .leading, spacing: 6) {
                                // Display native text; its value comes from this composition or the model
                                // values passed into it.
                                Text(article.title).font(.headline)
                                Text(article.summary).font(.subheadline).foregroundStyle(WorkshopTheme.secondaryText)
                            }
                            // Preserve the full vertical text measurement while still allowing horizontal
                            // wrapping.
                            .fixedSize(horizontal: false, vertical: true)
                            // Apply the declared size and alignment constraints at this point in the view’s
                            // modifier chain.
                            .frame(minHeight: 44, alignment: .leading)
                        }
                    }
                }
            }
        }
        // Set the title exposed by the surrounding navigation container.
        .navigationTitle(viewModel.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Reserve the full reading width at accessibility sizes instead of shrinking a long topic name.
struct LearningTopicLabel: View {
    // Text used as the visible title or control label for this value.
    let title: String
    let count: Int
    // System text-size preference used to choose an accessible layout.
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        // Arrange these controls or labels horizontally, using the declared spacing and alignment.
        HStack(alignment: .top, spacing: 12) {
            // Arrange these child views vertically; the declared alignment and spacing control their shared
            // layout.
            VStack(alignment: .leading, spacing: 6) {
                // Display native text; its value comes from this composition or the model values passed
                // into it.
                Text(title).font(.headline)
                    // Preserve the full vertical text measurement while still allowing horizontal wrapping.
                    .fixedSize(horizontal: false, vertical: true)
                Text(count == 1 ? "1 article" : "\(count) articles").font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(WorkshopTheme.secondaryText)
            }
            // Apply the declared size and alignment constraints at this point in the view’s modifier chain.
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
