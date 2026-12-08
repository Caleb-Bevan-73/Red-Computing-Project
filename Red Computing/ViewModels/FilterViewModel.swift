// Owns active filter criteria and localized input while preserving choices that become unavailable.

import Foundation
import Observation

struct ActiveFilterSummary: Identifiable {
    let id: FilterID
    let title: LocalizedStringResource
    let detail: String
}

/// Transient presentation state shared by one screen's filter controls/results.
/// It knows capabilities and criteria, never an editable build or a storage service.
@MainActor
@Observable
final class FilterViewModel {
    private(set) var facets: [FilterFacet] = []
    private(set) var criteria: [FilterID: FilterCriterion] = [:]
    private(set) var minimumInputs: [FilterID: String] = [:]
    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored private var locale = Locale.current
    @ObservationIgnored private var rememberedFacets: [FilterID: FilterFacet] = [:]

    var activeCount: Int { criteria.count }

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

    func isSelected(_ value: FilterChoiceValue, for id: FilterID) -> Bool {
        if case .choices(let selected) = criteria[id] { return selected.contains(value) }
        return false
    }

    func setChoice(_ value: FilterChoiceValue, for id: FilterID, selected: Bool) {
        var values: Set<FilterChoiceValue> = []
        if case .choices(let existing) = criteria[id] { values = existing }
        if selected { values.insert(value) } else { values.remove(value) }
        criteria[id] = values.isEmpty ? nil : .choices(values)
        onChange?()
    }

    func isEnabled(_ id: FilterID) -> Bool { criteria[id] == .flag }

    func setEnabled(_ enabled: Bool, for id: FilterID) {
        criteria[id] = enabled ? .flag : nil
        onChange?()
    }

    func setMinimum(_ text: String, for id: FilterID) {
        // Keep exactly what the user typed for editing, alongside a separately parsed
        // criterion. Invalid text remains active and can show an explanation instead of vanishing.
        minimumInputs[id] = text
        criteria[id] = FilterEngine.minimum(text, locale: locale)
        onChange?()
    }

    func remove(_ id: FilterID) {
        criteria[id] = nil
        minimumInputs[id] = nil
        onChange?()
    }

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
