// Presents searchable component candidates while retaining access to the current selection.

import SwiftUI

struct PartSelectionView: View {
    @Bindable var search: ComponentSearchViewModel
    @Environment(\.locale) private var locale
    private var kind: PartKind { search.kind }
    private var viewModel: MyBuildsViewModel { search.workspace }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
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
                    Button("Remove unavailable \(kind.title)") { search.select("") }
                        .buttonStyle(WorkshopButtonStyle()).disabled(!viewModel.canEdit)
                } else if let hidden = search.hiddenSelection {
                    Text("Selected component hidden by search or filters: \(hidden). Your selection is unchanged.")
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
                ForEach(search.visibleResults) { option in
                    ComponentSearchOptionView(option: option, search: search)
                }
                if search.hasMoreResults {
                    Button("Show More \(kind.title) Options", action: search.showMoreResults)
                        .buttonStyle(WorkshopButtonStyle())
                        .accessibilityIdentifier("componentShowMore")
                }
            }
            .padding(24)
            .frame(maxWidth: 850)
            .frame(maxWidth: .infinity)
        }
        .contentMargins(.vertical, 16, for: .scrollContent)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .scrollEdgeEffectHidden(true, for: .bottom)
        .navigationTitle(kind.title)
        // Initial synchronization prepares the lazily opened browser. Later changes
        // refresh cached candidates without replacing this category's query or filters.
        .onChange(of: viewModel.configuration, initial: true) { search.synchronize(locale: locale) }
        .onChange(of: viewModel.catalogParts) { search.synchronize(locale: locale) }
        .onChange(of: locale.identifier, initial: true) { search.synchronize(locale: locale) }
    }
}

private struct ComponentSearchOptionView: View {
    let option: PartOption
    let search: ComponentSearchViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            PartResourceView(part: option.part)
            ForEach(option.checks) { check in CompatibilityCheckView(check: check) }
            if search.workspace.configuration[search.kind] == option.id {
                Label("Selected", systemImage: "checkmark.circle").font(.headline)
                Button("Remove \(search.kind.title)") { search.select("") }
                    .buttonStyle(WorkshopButtonStyle()).disabled(!search.workspace.canEdit)
            } else {
                Button("Select \(option.part.name)") { search.select(option.id) }
                    .accessibilityValue(option.part.detail)
                    .buttonStyle(WorkshopButtonStyle(prominent: true))
                    .disabled(!option.canSelect || !search.workspace.canEdit)
            }
            Divider()
        }
    }
}
