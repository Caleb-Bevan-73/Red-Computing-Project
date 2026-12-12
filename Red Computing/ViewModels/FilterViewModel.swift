// Owns active filter criteria and localized input while preserving choices that become unavailable.
// Own the user's editable choices and minimum text for a screen's filter controls.
// Display summaries and remembered facets explain active criteria even when a capability disappears.

import Foundation
import Observation

struct ActiveFilterSummary: Identifiable {
    // Identifies this value within its owning collection or stored snapshot.
    let id: FilterID
    // Text used as the visible title or control label for this value.
    let title: LocalizedStringResource
    // Additional readable context shown with the primary product or record name.
    let detail: String
}

/// Transient presentation state shared by one screen's filter controls/results.
/// It knows capabilities and criteria, never an editable build or a storage service.
@MainActor
@Observable
final class FilterViewModel {
    // Available filter controls and their display choices for the current source data.
    private(set) var facets: [FilterFacet] = []
    // Typed requirements currently applied by the filter engine.
    private(set) var criteria: [FilterID: FilterCriterion] = [:]
    // Original minimum-field text, including incomplete input that must remain visible while editing.
    private(set) var minimumInputs: [FilterID: String] = [:]
    // Callback that tells the owning presentation model to recompute results after a filter edit.
    @ObservationIgnored var onChange: (() -> Void)?
    // Locale used by this presentation or matching operation; raw record identifiers are not localized.
    @ObservationIgnored private var locale = Locale.current
    // Previously available facet descriptions used to explain still-active criteria.
    @ObservationIgnored private var rememberedFacets: [FilterID: FilterFacet] = [:]

    var activeCount: Int { criteria.count }

    // Update available controls while remembering descriptions needed to explain still-active criteria.
    /// Refreshes available controls and number formatting without silently removing active requirements.
    func synchronize(_ facets: [FilterFacet], locale: Locale) {
        if self.locale.identifier != locale.identifier {
            for (id, criterion) in criteria {
                if case .minimum(let value) = criterion {
                    minimumInputs[id] = value.formatted(.number.grouping(.never).precision(.significantDigits(1...17)).locale(locale))
                }
            }
        }
        self.locale = Locale(identifier: locale.identifier)
        self.facets = facets
        for facet in facets { rememberedFacets[facet.id] = facet }
        // Do not clear criteria when a choice/capability disappears from the source.
    }

    // Read the selected categorical values without exposing the criteria dictionary's representation to
    // views.
    /// Keep removed active choices individually editable without changing the
    /// base options used for facet derivation or broadening the predicate.
    func choices(for facet: FilterFacet) -> [FilterChoice] {
        guard case .choices(let selected) = criteria[facet.id] else { return facet.choices }
        let missing = selected.filter { value in !facet.choices.contains { $0.value == value } }
            .sorted { $0.precedes($1, unit: facet.unit, locale: locale) }
        return facet.choices + missing.map { value in
            let label = value.label(unit: facet.unit, locale: locale)
            return FilterChoice(value: value, title: String(localized: "\(label) (unavailable)", locale: locale))
        }
    }

    // Check one categorical choice so rows can show the correct selection affordance.
    func isSelected(_ value: FilterChoiceValue, for id: FilterID) -> Bool {
        if case .choices(let selected) = criteria[id] { return selected.contains(value) }
        return false
    }

    // Update one group's selected set, then notify the owning screen to recompute its results.
    func setChoice(_ value: FilterChoiceValue, for id: FilterID, selected: Bool) {
        var values: Set<FilterChoiceValue> = []
        if case .choices(let existing) = criteria[id] { values = existing }
        if selected { values.insert(value) } else { values.remove(value) }
        criteria[id] = values.isEmpty ? nil : .choices(values)
        onChange?()
    }

    // Expose whether the flag criterion is active for this capability.
    func isEnabled(_ id: FilterID) -> Bool { criteria[id] == .flag }

    // Add or remove the flag requirement and notify the result-producing model.
    func setEnabled(_ enabled: Bool, for id: FilterID) {
        criteria[id] = enabled ? .flag : nil
        onChange?()
    }

    // Keep the editable text and its parsed criterion together, including an explicit invalid-input state.
    func setMinimum(_ text: String, for id: FilterID) {
        // Keep exactly what the user typed for editing, alongside a separately parsed
        // criterion. Invalid text remains active and can show an explanation instead of vanishing.
        minimumInputs[id] = text
        criteria[id] = FilterEngine.minimum(text, locale: locale)
        onChange?()
    }

    // Clear one active requirement and its corresponding editable minimum text.
    func remove(_ id: FilterID) {
        criteria[id] = nil
        minimumInputs[id] = nil
        onChange?()
    }

    // Clear active criteria and minimum-field text, then request a result refresh.
    func reset() {
        criteria = [:]
        minimumInputs = [:]
        onChange?()
    }

    var summaries: [ActiveFilterSummary] {
        // List current controls first, then any active controls missing from this
        // source. The latter still need visible summaries so the user can remove them.
        let ordered = facets.map(\.id) + criteria.keys.filter { id in !facets.contains { $0.id == id } }
            .sorted { $0.rawValue < $1.rawValue }
        return ordered.compactMap { id in
            guard let criterion = criteria[id] else { return nil }
            let facet = facets.first { $0.id == id }
            // A removed facet no longer describes available data, but its remembered label
            // and unit still explain the active requirement without relaxing the predicate.
            let metadata = facet ?? rememberedFacets[id]
            let title = metadata?.title ?? "Unavailable filter"
            let detail: String
            switch criterion {
            case .flag:
                detail = String(localized: "On", locale: locale)
            case .invalidMinimum:
                detail = String(localized: "Enter a finite, nonnegative number, or clear this filter.", locale: locale)
            case .minimum(let value):
                if case .minimum(let unit) = metadata?.control {
                    let label = unit.label(value, locale: locale)
                    if facet?.maximum.map({ $0 < value }) ?? true {
                        detail = String(localized: "At least \(label) (unavailable in current data)", locale: locale)
                    } else {
                        detail = String(localized: "At least \(label)", locale: locale)
                    }
                } else { detail = value.formatted(.number.locale(locale)) }
            case .choices(let values):
                detail = values.sorted { $0.precedes($1, unit: metadata?.unit, locale: locale) }.map { value in
                    let label = metadata?.choices.first { $0.value == value }?.title
                        ?? value.label(unit: metadata?.unit, locale: locale)
                    if facet?.choices.contains(where: { $0.value == value }) != true {
                        return String(localized: "\(label) (unavailable)", locale: locale)
                    }
                    return label
                }.formatted(.list(type: .or).locale(locale))
            }
            let unavailable = facet == nil ? String(localized: "\(detail) · Filter unavailable", locale: locale) : detail
            return ActiveFilterSummary(id: id, title: title, detail: unavailable)
        }
    }

    // Explain a minimum input using the facet's supported range and current validation state.
    func minimumNotice(for facet: FilterFacet) -> String? {
        if criteria[facet.id] == .invalidMinimum {
            return String(localized: "Enter a finite, nonnegative number using the decimal separator for your locale. Leave blank for no minimum.", locale: locale)
        }
        if case .minimum(let value) = criteria[facet.id], facet.maximum.map({ $0 < value }) ?? true {
            return String(localized: "No current value meets this minimum. The requirement is retained until you change or clear it.", locale: locale)
        }
        return nil
    }
}
