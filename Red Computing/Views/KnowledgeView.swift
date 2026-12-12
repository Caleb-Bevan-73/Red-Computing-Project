// Composes the searchable learning library and article navigation.
// Compose the Learn introduction, permanent privacy entry, search, filters, and topic results.
// Search-dependent educational content does not control whether the privacy route is available.

import SwiftUI

struct KnowledgeView: View {
    var onboarding: OnboardingViewModel? = nil
    var revealBuilds: () -> Void = {}
    // Retain this observable presentation model across SwiftUI body evaluations.
    @State private var viewModel = KnowledgeViewModel()
    // Whether the search control should own keyboard focus.
    @FocusState private var searchFocused: Bool
    // Locale used by this presentation or matching operation; raw record identifiers are not localized.
    @Environment(\.locale) private var locale
    // System text-size preference used to choose an accessible layout.
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        // Create bindings to properties of the existing observable reference without creating another model
        // instance.
        @Bindable var viewModel = viewModel

        // Separate the reading viewport from translucent navigation and tab bars.
        ScrollView {
            // Arrange these child views vertically; the declared alignment and spacing control their shared
            // layout.
            VStack(alignment: .leading, spacing: 20) {
                PageIntroView(eyebrow: "THE KNOWLEDGE LIBRARY", title: "Know what goes\ninto your build.",
                          subtitle: "A little context makes every component choice clearer.", icon: "books.vertical")
                // Privacy access belongs to the Learn root, independently of article search,
                // category filters, empty results, or the onboarding presentation.
                NavigationLink {
                    // Use the existing Learn stack for a native push; this route does not depend on search
                    // results or category filtering.
                    PrivacyPolicyView()
                } label: {
                    // Supply readable text and a symbol together; the surrounding label style controls
                    // their presentation.
                    Label("Privacy Policy", systemImage: "doc.text")
                        .font(.body)
                        // Apply the declared size and alignment constraints at this point in the view’s
                        // modifier chain.
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                // Apply the chosen control appearance while the enclosing button or link retains its
                // action.
                .buttonStyle(WorkshopButtonStyle())
                // Expose a stable automation identifier; this is separate from the user-facing VoiceOver
                // label.
                .accessibilityIdentifier("privacyPolicyEntry")
                VStack(alignment: .leading, spacing: 8) {
                    // Display native text; its value comes from this composition or the model values passed
                    // into it.
                    Text("Search articles").font(.headline)
                    // Bind editable text to its source of truth so typing updates the owning presentation
                    // state.
                    TextField("Search articles", text: $viewModel.query,
                              prompt: Text("Search guides").foregroundStyle(WorkshopTheme.secondaryText), axis: .vertical)
                        .font(.body)
                        // Preserve the full vertical text measurement while still allowing horizontal
                        // wrapping.
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                        .onTapGesture { searchFocused = true }
                        .accessibilityIdentifier("articleSearchField")
                        // Supply an explicit human-readable name for assistive technologies.
                        .accessibilityLabel("Search articles")
                        .accessibilityAddTraits(.isSearchField)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                        // Connect keyboard focus to local focus state so the screen can request or dismiss
                        // editing.
                        .focused($searchFocused)
                        .onSubmit { searchFocused = false }
                    if !viewModel.query.isEmpty {
                        // Keep the activation closure separate from the label: constructing the view does
                        // not run the action.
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
                // Apply the shared card surface and spacing without moving presentation or domain logic
                // into the style.
                .workshopCard()
                FilterBarView(filters: viewModel.filters, scope: String(localized: "Learn articles"), identifier: "articleFilters",
                              resultCount: viewModel.articles.count, totalCount: viewModel.totalCount)
                // These empty states reflect different stages of the pipeline: no library,
                // no text matches, or matches excluded by active categories.
                if viewModel.libraryIsEmpty {
                    // Explain the unavailable or empty state explicitly instead of leaving a silently blank
                    // content area.
                    ContentUnavailableView("No guides available", systemImage: "books.vertical",
                                           description: Text("The bundled guide library is empty."))
                } else if viewModel.textMatchCount == 0 {
                    ContentUnavailableView.search(text: viewModel.query)
                } else if viewModel.articles.isEmpty {
                    Text("Text matches are excluded by active category filters. Reset Filters to see these articles.")
                }
                if viewModel.isSearching {
                    // Build repeated child views from these values; the supplied identity lets SwiftUI
                    // associate each child with its data.
                    ForEach(viewModel.articles) { article in
                        ArticleLinkView(article: article)
                    }
                } else {
                    ForEach(viewModel.topics) { topic in
                        // Push the declared destination through the surrounding navigation stack when this
                        // link is activated.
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
            // Inset this view at this point in the modifier chain; modifier order affects the resulting
            // layout.
            .padding(.vertical, 24)
            .padding(.horizontal, dynamicTypeSize.isAccessibilitySize ? 12 : 24)
            .frame(maxWidth: 850)
            .frame(maxWidth: .infinity)
        }
        .padding(.vertical, 16)
        // Set the title exposed by the surrounding navigation container.
        .navigationTitle("Learn")
        // Place the following actions in the system toolbar or keyboard toolbar using their declared
        // placements.
        .toolbar {
            if let onboarding {
                ToolbarItem(placement: .primaryAction) {
                    NavigationLink {
                        // Let content scroll through the available viewport instead of assuming it fits on
                        // one screen.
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
        // Run the declared synchronization when this dependency changes; the layout continues to describe
        // current state.
        .onChange(of: locale.identifier, initial: true) { viewModel.updateLocale(locale) }
    }
}
