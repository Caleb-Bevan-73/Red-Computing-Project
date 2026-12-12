// Presents searchable component candidates while retaining access to the current selection.
// Present searched, filtered, and paged product options for one component category.
// Selecting a row delegates the selection decision to the shared build model.

import SwiftUI

struct PartSelectionView: View {
    // Create bindings to properties of the existing observable reference without creating another model
    // instance.
    @Bindable var search: ComponentSearchViewModel
    // Locale used by this presentation or matching operation; raw record identifiers are not localized.
    @Environment(\.locale) private var locale
    // Typed category that selects the applicable component or presentation path.
    private var kind: PartKind { search.kind }
    // Presentation model supplying this view with prepared state and user-action methods.
    private var viewModel: MyBuildsViewModel { search.workspace }

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        // Let content scroll through the available viewport instead of assuming it fits on one screen.
        ScrollView {
            // Arrange these child views vertically; the declared alignment and spacing control their shared
            // layout.
            VStack(alignment: .leading, spacing: 24) {
                // Display native text; its value comes from this composition or the model values passed
                // into it.
                Text("One \(kind.title) per build. Incompatible choices are unavailable; conditional and unknown checks need your attention.")
                    .font(.subheadline).foregroundStyle(WorkshopTheme.secondaryText)
                ScopedSearchField(title: "Search \(kind.title) options", placeholder: "Name, SKU or catalog descriptor",
                                  identifier: "componentSearchField", query: $search.query)
                FilterBarView(filters: search.filters, scope: kind.title, identifier: "componentFilters",
                              resultCount: search.results.count, totalCount: search.totalCount)
                Text("Results: \(search.results.count) of \(search.totalCount) options")
                    .font(.subheadline).accessibilityIdentifier("componentSearchCount")
                if let selected = viewModel.selectedPart(for: kind), search.hiddenSelection == nil {
                    Text("Current selection: \(selected.name)").font(.subheadline)
                }
                if let unavailable = viewModel.unavailableSelection(for: kind) {
                    Text("Unavailable selection: \(unavailable). It is retained until you replace or remove it.")
                    // Keep the activation closure separate from the label: constructing the view does not
                    // run the action.
                    Button("Remove unavailable \(kind.title)") { search.select("") }
                        // Apply the chosen control appearance while the enclosing button or link retains
                        // its action.
                        .buttonStyle(WorkshopButtonStyle()).disabled(!viewModel.canEdit)
                } else if let hidden = search.hiddenSelection {
                    Text("Selected component hidden by search or filters: \(hidden). Your selection is unchanged.")
                        // Expose a stable automation identifier; this is separate from the user-facing
                        // VoiceOver label.
                        .accessibilityIdentifier("hiddenComponentSelection")
                    Button("Remove selected \(kind.title)") { search.select("") }
                        .buttonStyle(WorkshopButtonStyle()).disabled(!viewModel.canEdit)
                }
                // Distinguish unavailable source data, zero text matches, and matches removed
                // by filters; each case calls for a different user correction.
                if search.totalCount == 0 {
                    Text("No catalog options are available in this category.")
                } else if search.textMatchCount == 0 {
                    Text("No text matches in \(kind.title). Try a name, SKU or catalog descriptor, or clear search.")
                } else if search.results.isEmpty {
                    Text("Text matches are excluded by active filters. Reset Filters to review their specifications and compatibility explanations.")
                }
                // Build repeated child views from these values; the supplied identity lets SwiftUI
                // associate each child with its data.
                ForEach(search.visibleResults) { option in
                    ComponentSearchOptionView(option: option, search: search)
                }
                if search.hasMoreResults {
                    Button("Show More \(kind.title) Options", action: search.showMoreResults)
                        .buttonStyle(WorkshopButtonStyle())
                        .accessibilityIdentifier("componentShowMore")
                }
            }
            // Inset this view at this point in the modifier chain; modifier order affects the resulting
            // layout.
            .padding(24)
            // Apply the declared size and alignment constraints at this point in the view’s modifier chain.
            .frame(maxWidth: 850)
            .frame(maxWidth: .infinity)
        }
        // Reserve space inside the scroll content, distinct from padding around the container itself.
        .contentMargins(.vertical, 16, for: .scrollContent)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .scrollEdgeEffectHidden(true, for: .bottom)
        // Set the title exposed by the surrounding navigation container.
        .navigationTitle(kind.title)
        // Initial synchronization prepares the lazily opened browser. Later changes
        // refresh cached candidates without replacing this category's query or filters.
        .onChange(of: viewModel.configuration, initial: true) { search.synchronize(locale: locale) }
        // Run the declared synchronization when this dependency changes; the layout continues to describe
        // current state.
        .onChange(of: viewModel.catalogParts) { search.synchronize(locale: locale) }
        .onChange(of: locale.identifier, initial: true) { search.synchronize(locale: locale) }
    }
}

private struct ComponentSearchOptionView: View {
    let option: PartOption
    let search: ComponentSearchViewModel

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        // Arrange these child views vertically; the declared alignment and spacing control their shared
        // layout.
        VStack(alignment: .leading, spacing: 16) {
            PartResourceView(part: option.part)
            // Build repeated child views from these values; the supplied identity lets SwiftUI associate
            // each child with its data.
            ForEach(option.checks) { check in CompatibilityCheckView(check: check) }
            if search.workspace.configuration[search.kind] == option.id {
                // Supply readable text and a symbol together; the surrounding label style controls their
                // presentation.
                Label("Selected", systemImage: "checkmark.circle").font(.headline)
                // Keep the activation closure separate from the label: constructing the view does not run
                // the action.
                Button("Remove \(search.kind.title)") { search.select("") }
                    // Apply the chosen control appearance while the enclosing button or link retains its
                    // action.
                    .buttonStyle(WorkshopButtonStyle()).disabled(!search.workspace.canEdit)
            } else {
                Button("Select \(option.part.name)") { search.select(option.id) }
                    .accessibilityValue(option.part.detail)
                    .buttonStyle(WorkshopButtonStyle(prominent: true))
                    // Prevent activation when the supplied condition is true while keeping the control
                    // visible.
                    .disabled(!option.canSelect || !search.workspace.canEdit)
            }
            Divider()
        }
    }
}
