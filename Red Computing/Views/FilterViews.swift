// Presents typed filter controls; criteria belong to the view model and keyboard focus stays local.

import SwiftUI

/// Reused by each scoped browser. Sheet visibility is view-local; criteria are
/// retained by that browser's view model through navigation and dismissal.
struct FilterBarView: View {
    let filters: FilterViewModel
    let scope: String
    let identifier: String
    let resultCount: Int
    let totalCount: Int
    @State private var showingFilters = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                showingFilters = true
            } label: {
                Label("Filters (\(filters.activeCount))", systemImage: "line.3.horizontal.decrease")
            }
            .buttonStyle(WorkshopButtonStyle())
            .accessibilityIdentifier(identifier)
            .accessibilityHint("Opens filters for \(scope). Changes apply immediately.")
            if filters.activeCount > 0 {
                Text("Active filter groups: \(filters.activeCount)")
                    .font(.subheadline)
                    .accessibilityIdentifier(identifier + "Count")
                ForEach(filters.summaries) { summary in
                    ActiveFilterRow(summary: summary, filters: filters)
                }
                Button("Reset Filters", action: filters.reset)
                    .buttonStyle(WorkshopButtonStyle())
                    .accessibilityIdentifier(identifier + "Reset")
            }
        }
        .sheet(isPresented: $showingFilters) {
            FilterSheetView(filters: filters, scope: scope, resultCount: resultCount, totalCount: totalCount)
        }
    }
}

private struct ActiveFilterRow: View {
    let summary: ActiveFilterSummary
    let filters: FilterViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(summary.title).font(.headline)
            Text(summary.detail).font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                filters.remove(summary.id)
            } label: {
                Text("Remove \(Text(summary.title)) filter")
            }
            .buttonStyle(WorkshopButtonStyle())
            .accessibilityIdentifier("removeFilter-" + summary.id.rawValue)
        }
    }
}

private struct FilterSheetView: View {
    let filters: FilterViewModel
    let scope: String
    let resultCount: Int
    let totalCount: Int
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(scope).font(.title2.bold()).accessibilityAddTraits(.isHeader)
                    Text("Changes apply immediately. Done or dismissing this sheet keeps your filters. Clear Search keeps filters; Reset Filters keeps search text.")
                    Text("Results: \(resultCount) of \(totalCount)")
                        .accessibilityIdentifier("filterSheetResults")
                    Text("Choose any values within a group. Different groups and search must all match. Items with unspecified values may be excluded by active requirements.")
                        .font(.subheadline).foregroundStyle(WorkshopTheme.secondaryText)
                    // Each facet carries a typed control description from the view model.
                    // The same view can render choices, minimums, and flags without knowing the product category.
                    ForEach(filters.facets) { facet in
                        FilterFacetControls(facet: facet, filters: filters)
                    }
                    if filters.activeCount > 0 {
                        Button("Reset Filters", action: filters.reset)
                            .buttonStyle(WorkshopButtonStyle())
                            .accessibilityIdentifier("filterSheetReset")
                    }
                }
                .padding(24)
                .frame(maxWidth: 750, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            // Keep the scalable Done action outside the scrolling controls, with safe-area
            // space reserved for it so the final filter is not hidden underneath the footer.
            .safeAreaInset(edge: .bottom) {
                Button("Done") { dismiss() }
                    .font(.body)
                    .buttonStyle(WorkshopButtonStyle())
                    .accessibilityIdentifier("filtersDone")
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding()
                    .background(WorkshopTheme.cardBackground)
            }
        }
    }
}

private struct FilterFacetControls: View {
    let facet: FilterFacet
    let filters: FilterViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch facet.control {
            case .choices:
                Text(facet.title).font(.headline).accessibilityAddTraits(.isHeader)
                if facet.choices.isEmpty { Text("No specified values in the current data.") }
                ForEach(filters.choices(for: facet)) { choice in
                    Toggle(isOn: Binding(
                        get: { filters.isSelected(choice.value, for: facet.id) },
                        set: { filters.setChoice(choice.value, for: facet.id, selected: $0) }
                    )) {
                        Text(choice.title).fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityIdentifier("filterChoice-" + facet.id.rawValue + "-" + choice.value.identifier)
                }
            case .minimum(let unit):
                MinimumFilterField(facet: facet, unit: unit, filters: filters)
            case .flag:
                Toggle(isOn: Binding(get: { filters.isEnabled(facet.id) },
                                     set: { filters.setEnabled($0, for: facet.id) })) {
                    Text(facet.title).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier(facet.id == .hideKnownIncompatible ? "hideKnownIncompatible" : facet.id.rawValue)

            }
            if let explanation = facet.explanation { Text(explanation).font(.subheadline) }
            if filters.criteria[facet.id] != nil {
                Button("Clear \(Text(facet.title))") { filters.remove(facet.id) }
                    .buttonStyle(WorkshopButtonStyle())
                    .accessibilityIdentifier("clearFilter-" + facet.id.rawValue)
            }
        }
        .workshopCard()
    }
}

private struct MinimumFilterField: View {
    let facet: FilterFacet
    let unit: FilterUnit
    let filters: FilterViewModel
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(facet.title).font(.headline).accessibilityAddTraits(.isHeader)
            Text("Units: \(Text(unit.title)) · Inclusive minimum")
                .font(.subheadline)
            TextField(String(localized: facet.title), text: Binding(
                get: { filters.minimumInputs[facet.id] ?? "" },
                set: { filters.setMinimum($0, for: facet.id) }
            ), prompt: Text("No minimum").foregroundStyle(WorkshopTheme.secondaryText), axis: .vertical)
                .font(.body)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .onTapGesture { focused = true }
                .focused($focused)
                .keyboardType(.decimalPad)
                .submitLabel(.done)
                .onSubmit { focused = false }
                .accessibilityLabel(Text("\(Text(facet.title)), \(Text(unit.accessibilityTitle))"))
                .accessibilityIdentifier("filterMinimum-" + facet.id.rawValue)
            // A decimal keyboard may not offer a Return key. This action ends local
            // focus only; the typed text and live criterion remain in the filter view model.
            if focused {
                Button("Done Editing Minimum") { focused = false }
                    .buttonStyle(WorkshopButtonStyle())
            }
            if let notice = filters.minimumNotice(for: facet) {
                Text(notice).font(.subheadline)
                    .accessibilityIdentifier("filterValidation-" + facet.id.rawValue)
            }
        }
    }
}
