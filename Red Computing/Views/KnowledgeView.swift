// Composes the searchable learning library and article navigation.

import SwiftUI

struct KnowledgeView: View {
    var onboarding: OnboardingViewModel? = nil
    var revealBuilds: () -> Void = {}
    @State private var viewModel = KnowledgeViewModel()
    @FocusState private var searchFocused: Bool
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        @Bindable var viewModel = viewModel

        // Separate the reading viewport from translucent navigation and tab bars.
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PageIntroView(eyebrow: "THE KNOWLEDGE LIBRARY", title: "Know what goes\ninto your build.",
                          subtitle: "A little context makes every component choice clearer.", icon: "books.vertical")
                // Privacy access belongs to the Learn root, independently of article search,
                // category filters, empty results, or the onboarding presentation.
                NavigationLink {
                    PrivacyPolicyView()
                } label: {
                    Label("Privacy Policy", systemImage: "doc.text")
                        .font(.body)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(WorkshopButtonStyle())
                .accessibilityIdentifier("privacyPolicyEntry")
                VStack(alignment: .leading, spacing: 8) {
                    Text("Search articles").font(.headline)
                    TextField("Search articles", text: $viewModel.query,
                              prompt: Text("Search guides").foregroundStyle(WorkshopTheme.secondaryText), axis: .vertical)
                        .font(.body)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                        .onTapGesture { searchFocused = true }
                        .accessibilityIdentifier("articleSearchField")
                        .accessibilityLabel("Search articles")
                        .accessibilityAddTraits(.isSearchField)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                        .focused($searchFocused)
                        .onSubmit { searchFocused = false }
                    if !viewModel.query.isEmpty {
                        Button("Clear Search") { viewModel.query = "" }
                            .buttonStyle(WorkshopButtonStyle())
                            .accessibilityIdentifier("articleSearchClear")
                    }
                    if searchFocused {
                        Button("Done") { searchFocused = false }
                            .font(.body)
                            .buttonStyle(WorkshopButtonStyle())
                            .accessibilityLabel("Done Editing Search")
                            .accessibilityIdentifier("articleSearchFieldKeyboardDone")
                    }
                    Text("Search titles, categories, summaries and article text.").font(.subheadline)
                    Text("Results: \(viewModel.articles.count) of \(viewModel.totalCount) articles")
                        .font(.subheadline).accessibilityIdentifier("articleSearchCount")
                }
                .workshopCard()
                FilterBarView(filters: viewModel.filters, scope: String(localized: "Learn articles"), identifier: "articleFilters",
                              resultCount: viewModel.articles.count, totalCount: viewModel.totalCount)
                // These empty states reflect different stages of the pipeline: no library,
                // no text matches, or matches excluded by active categories.
                if viewModel.libraryIsEmpty {
                    ContentUnavailableView("No guides available", systemImage: "books.vertical",
                                           description: Text("The bundled guide library is empty."))
                } else if viewModel.textMatchCount == 0 {
                    ContentUnavailableView.search(text: viewModel.query)
                } else if viewModel.articles.isEmpty {
                    Text("Text matches are excluded by active category filters. Reset Filters to see these articles.")
                }
                if viewModel.isSearching {
                    ForEach(viewModel.articles) { article in
                        ArticleLinkView(article: article)
                    }
                } else {
                    ForEach(viewModel.topics) { topic in
                        NavigationLink {
                            LearningTopicView(topic: topic)
                        } label: {
                            LearningTopicLabel(title: topic.id, count: topic.articles.count)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("learnTopic-" + topic.id)
                    }
                }
            }
            .padding(.vertical, 24)
            .padding(.horizontal, dynamicTypeSize.isAccessibilitySize ? 12 : 24)
            .frame(maxWidth: 850)
            .frame(maxWidth: .infinity)
        }
        .padding(.vertical, 16)
        .navigationTitle("Learn")
        .toolbar {
            if let onboarding {
                ToolbarItem(placement: .primaryAction) {
                    NavigationLink {
                        ScrollView {
                            GettingStartedView(onboarding: onboarding, revealBuilds: revealBuilds)
                                .padding(24).frame(maxWidth: 760).frame(maxWidth: .infinity)
                        }
                        .navigationTitle("Getting Started")
                    } label: {
                        Label("Getting Started", systemImage: "questionmark.circle")
                    }
                    .accessibilityLabel("Getting Started")
                }
            }
        }
        .onChange(of: locale.identifier, initial: true) { viewModel.updateLocale(locale) }
    }
}
