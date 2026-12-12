// Presents typed filter controls; criteria belong to the view model and keyboard focus stays local.
// Render filter summaries, the editing sheet, choice controls, and minimum input fields.
// All controls edit the same filter view model, keeping chips and sheet state synchronized.

import SwiftUI

/// Reused by each scoped browser. Sheet visibility is view-local; criteria are
/// retained by that browser's view model through navigation and dismissal.
struct FilterBarView: View {
    // Shared filter presentation state used by both active summaries and editing controls.
    let filters: FilterViewModel
    let scope: String
    let identifier: String
    let resultCount: Int
    let totalCount: Int
    // Local sheet-visibility state; dismissing the sheet does not replace the filter model.
    @State private var showingFilters = false

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        // Arrange these child views vertically; the declared alignment and spacing control their shared
        // layout.
        VStack(alignment: .leading, spacing: 12) {
            // Keep the activation closure separate from the label: constructing the view does not run the
            // action.
            Button {
                showingFilters = true
            } label: {
                // Supply readable text and a symbol together; the surrounding label style controls their
                // presentation.
                Label("Filters (\(filters.activeCount))", systemImage: "line.3.horizontal.decrease")
            }
            // Apply the chosen control appearance while the enclosing button or link retains its action.
            .buttonStyle(WorkshopButtonStyle())
            // Expose a stable automation identifier; this is separate from the user-facing VoiceOver label.
            .accessibilityIdentifier(identifier)
            .accessibilityHint("Opens filters for \(scope). Changes apply immediately.")
            if filters.activeCount > 0 {
                // Display native text; its value comes from this composition or the model values passed
                // into it.
                Text("Active filter groups: \(filters.activeCount)")
                    .font(.subheadline)
                    .accessibilityIdentifier(identifier + "Count")
                // Build repeated child views from these values; the supplied identity lets SwiftUI
                // associate each child with its data.
                ForEach(filters.summaries) { summary in
                    ActiveFilterRow(summary: summary, filters: filters)
                }
                Button("Reset Filters", action: filters.reset)
                    .buttonStyle(WorkshopButtonStyle())
                    .accessibilityIdentifier(identifier + "Reset")
            }
        }
        // Connect modal presentation to the supplied state; dismissing it follows the declared binding and
        // callbacks.
        .sheet(isPresented: $showingFilters) {
            FilterSheetView(filters: filters, scope: scope, resultCount: resultCount, totalCount: totalCount)
        }
    }
}

private struct ActiveFilterRow: View {
    let summary: ActiveFilterSummary
    // Shared filter presentation state used by both active summaries and editing controls.
    let filters: FilterViewModel

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        // Arrange these child views vertically; the declared alignment and spacing control their shared
        // layout.
        VStack(alignment: .leading, spacing: 4) {
            // Display native text; its value comes from this composition or the model values passed into
            // it.
            Text(summary.title).font(.headline)
            Text(summary.detail).font(.subheadline)
                // Preserve the full vertical text measurement while still allowing horizontal wrapping.
                .fixedSize(horizontal: false, vertical: true)
            // Keep the activation closure separate from the label: constructing the view does not run the
            // action.
            Button {
                filters.remove(summary.id)
            } label: {
                Text("Remove \(Text(summary.title)) filter")
            }
            // Apply the chosen control appearance while the enclosing button or link retains its action.
            .buttonStyle(WorkshopButtonStyle())
            // Expose a stable automation identifier; this is separate from the user-facing VoiceOver label.
            .accessibilityIdentifier("removeFilter-" + summary.id.rawValue)
        }
    }
}

private struct FilterSheetView: View {
    // Shared filter presentation state used by both active summaries and editing controls.
    let filters: FilterViewModel
    let scope: String
    let resultCount: Int
    let totalCount: Int
    // System presentation action supplied by the surrounding view hierarchy.
    @Environment(\.dismiss) private var dismiss

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        // Use the existing navigation container to own this task’s push history and native Back behavior.
        NavigationStack {
            // Let content scroll through the available viewport instead of assuming it fits on one screen.
            ScrollView {
                // Arrange these child views vertically; the declared alignment and spacing control their
                // shared layout.
                VStack(alignment: .leading, spacing: 20) {
                    // Display native text; its value comes from this composition or the model values passed
                    // into it.
                    Text(scope).font(.title2.bold()).accessibilityAddTraits(.isHeader)
                    Text("Changes apply immediately. Done or dismissing this sheet keeps your filters. Clear Search keeps filters; Reset Filters keeps search text.")
                    Text("Results: \(resultCount) of \(totalCount)")
                        // Expose a stable automation identifier; this is separate from the user-facing
                        // VoiceOver label.
                        .accessibilityIdentifier("filterSheetResults")
                    Text("Choose any values within a group. Different groups and search must all match. Items with unspecified values may be excluded by active requirements.")
                        .font(.subheadline).foregroundStyle(WorkshopTheme.secondaryText)
                    // Each facet carries a typed control description from the view model.
                    // The same view can render choices, minimums, and flags without knowing the product category.
                    ForEach(filters.facets) { facet in
                        FilterFacetControls(facet: facet, filters: filters)
                    }
                    if filters.activeCount > 0 {
                        // Keep the activation closure separate from the label: constructing the view does
                        // not run the action.
                        Button("Reset Filters", action: filters.reset)
                            // Apply the chosen control appearance while the enclosing button or link
                            // retains its action.
                            .buttonStyle(WorkshopButtonStyle())
                            .accessibilityIdentifier("filterSheetReset")
                    }
                }
                // Inset this view at this point in the modifier chain; modifier order affects the resulting
                // layout.
                .padding(24)
                // Apply the declared size and alignment constraints at this point in the view’s modifier
                // chain.
                .frame(maxWidth: 750, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            // Set the title exposed by the surrounding navigation container.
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
    // Shared filter presentation state used by both active summaries and editing controls.
    let filters: FilterViewModel

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        // Arrange these child views vertically; the declared alignment and spacing control their shared
        // layout.
        VStack(alignment: .leading, spacing: 12) {
            switch facet.control {
            case .choices:
                // Display native text; its value comes from this composition or the model values passed
                // into it.
                Text(facet.title).font(.headline).accessibilityAddTraits(.isHeader)
                if facet.choices.isEmpty { Text("No specified values in the current data.") }
                // Build repeated child views from these values; the supplied identity lets SwiftUI
                // associate each child with its data.
                ForEach(filters.choices(for: facet)) { choice in
                    Toggle(isOn: Binding(
                        get: { filters.isSelected(choice.value, for: facet.id) },
                        set: { filters.setChoice(choice.value, for: facet.id, selected: $0) }
                    )) {
                        Text(choice.title).fixedSize(horizontal: false, vertical: true)
                    }
                    // Expose a stable automation identifier; this is separate from the user-facing
                    // VoiceOver label.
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
                // Keep the activation closure separate from the label: constructing the view does not run
                // the action.
                Button("Clear \(Text(facet.title))") { filters.remove(facet.id) }
                    // Apply the chosen control appearance while the enclosing button or link retains its
                    // action.
                    .buttonStyle(WorkshopButtonStyle())
                    .accessibilityIdentifier("clearFilter-" + facet.id.rawValue)
            }
        }
        // Apply the shared card surface and spacing without moving presentation or domain logic into the
        // style.
        .workshopCard()
    }
}

private struct MinimumFilterField: View {
    let facet: FilterFacet
    // Unit that explains how the associated numeric values should be read.
    let unit: FilterUnit
    // Shared filter presentation state used by both active summaries and editing controls.
    let filters: FilterViewModel
    @FocusState private var focused: Bool

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        // Arrange these child views vertically; the declared alignment and spacing control their shared
        // layout.
        VStack(alignment: .leading, spacing: 12) {
            // Display native text; its value comes from this composition or the model values passed into
            // it.
            Text(facet.title).font(.headline).accessibilityAddTraits(.isHeader)
            Text("Units: \(Text(unit.title)) · Inclusive minimum")
                .font(.subheadline)
            // Bind editable text to its source of truth so typing updates the owning presentation state.
            TextField(String(localized: facet.title), text: Binding(
                get: { filters.minimumInputs[facet.id] ?? "" },
                set: { filters.setMinimum($0, for: facet.id) }
            ), prompt: Text("No minimum").foregroundStyle(WorkshopTheme.secondaryText), axis: .vertical)
                .font(.body)
                // Apply the declared size and alignment constraints at this point in the view’s modifier
                // chain.
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .onTapGesture { focused = true }
                // Connect keyboard focus to local focus state so the screen can request or dismiss editing.
                .focused($focused)
                .keyboardType(.decimalPad)
                .submitLabel(.done)
                .onSubmit { focused = false }
                // Supply an explicit human-readable name for assistive technologies.
                .accessibilityLabel(Text("\(Text(facet.title)), \(Text(unit.accessibilityTitle))"))
                // Expose a stable automation identifier; this is separate from the user-facing VoiceOver
                // label.
                .accessibilityIdentifier("filterMinimum-" + facet.id.rawValue)
            // A decimal keyboard may not offer a Return key. This action ends local
            // focus only; the typed text and live criterion remain in the filter view model.
            if focused {
                // Keep the activation closure separate from the label: constructing the view does not run
                // the action.
                Button("Done Editing Minimum") { focused = false }
                    // Apply the chosen control appearance while the enclosing button or link retains its
                    // action.
                    .buttonStyle(WorkshopButtonStyle())
            }
            if let notice = filters.minimumNotice(for: facet) {
                Text(notice).font(.subheadline)
                    .accessibilityIdentifier("filterValidation-" + facet.id.rawValue)
            }
        }
    }
}
