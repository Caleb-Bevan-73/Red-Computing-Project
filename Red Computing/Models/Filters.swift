// Defines filter values and matching rules shared by component browsing and GPU rankings.
// Represent filter capabilities, editable criteria, display choices, and matching rules.
// Choice groups use OR internally and combine with other groups using AND.

import Foundation

/// Stable capability identity, independent of localized labels or product IDs.
struct FilterID: RawRepresentable, Hashable, Sendable {
    // Machine-readable value used for equality, lookup, or persistence instead of a displayed label.
    let rawValue: String

    // Documented CPU socket used by compatibility matching.
    static let socket = Self(rawValue: "socket")
    static let memoryGeneration = Self(rawValue: "memory-generation")
    static let chipset = Self(rawValue: "chipset")
    static let capacity = Self(rawValue: "capacity")
    // Documented motherboard memory-speed value used by the basic check.
    static let memorySpeed = Self(rawValue: "memory-speed")
    // Documented storage connection type accepted by the board.
    static let storageInterface = Self(rawValue: "storage-interface")
    // Physical size designation used to match a component to its supported connection.
    static let formFactor = Self(rawValue: "form-factor")
    static let minimumWatts = Self(rawValue: "minimum-watts")
    static let minimumBenchmark = Self(rawValue: "minimum-benchmark")
    static let articleCategory = Self(rawValue: "article-category")
    static let hideKnownIncompatible = Self(rawValue: "hide-known-incompatible")
}

enum FilterChoiceValue: Hashable, Sendable {
    case text(String)
    case integer(Int)

    var identifier: String {
        switch self {
        case .text(let value): "text-" + value
        case .integer(let value): "integer-" + String(value)
        }
    }

    // Turn blank source text into missing data so an empty label does not become a selectable filter value.
    static func specified(_ text: String) -> Self? {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : .text(text)
    }

    // Sort numeric values numerically and other choices with localized numeric-aware ordering, breaking
    // ties by identity.
    func precedes(_ other: Self, unit: FilterUnit?, locale: Locale) -> Bool {
        if case .integer(let first) = self, case .integer(let second) = other { return first < second }
        let comparison = label(unit: unit, locale: locale).compare(
            other.label(unit: unit, locale: locale), options: .numeric, locale: locale)
        return comparison == .orderedSame ? identifier < other.identifier : comparison == .orderedAscending
    }

    // Format a readable choice or unit label without changing the underlying value used for matching.
    func label(unit: FilterUnit?, locale: Locale) -> String {
        switch self {
        case .text(let text): return text
        case .integer(let value): return unit?.label(Double(value), locale: locale)
            ?? value.formatted(.number.locale(locale))
        }
    }
}

enum FilterUnit: Hashable {
    case gigabytes, storageGigabytes, megatransfersPerSecond, watts, framesPerSecond
    case benchmark(String)

    // Text used as the visible title or control label for this value.
    var title: LocalizedStringResource {
        switch self {
        case .gigabytes, .storageGigabytes: "GB"
        case .megatransfersPerSecond: "MT/s"
        case .watts: "W"
        case .framesPerSecond: "FPS"
        case .benchmark(let unit): "\(unit)"
        }
    }

    var accessibilityTitle: LocalizedStringResource {
        switch self {
        case .gigabytes: "gigabytes"
        case .storageGigabytes: "advertised decimal gigabytes"
        case .megatransfersPerSecond: "megatransfers per second"
        case .watts: "watts"
        case .framesPerSecond: "frames per second"
        case .benchmark(let unit): "\(unit)"
        }
    }

    // Format a readable choice or unit label without changing the underlying value used for matching.
    func label(_ value: Double, locale: Locale) -> String {
        let number = value.formatted(.number.grouping(.never).precision(.significantDigits(1...17)).locale(locale))
        switch self {
        case .gigabytes: return String(localized: "\(number) GB", locale: locale)
        case .storageGigabytes:
            // Use TB only for exact decimal multiples, preserving the same underlying GB
            // value for filtering. This presentation choice performs no GiB conversion.
            if value >= 1_000, value.truncatingRemainder(dividingBy: 1_000) == 0 {
                let terabytes = (value / 1_000).formatted(.number.grouping(.never).precision(.significantDigits(1...17)).locale(locale))
                return String(localized: "\(terabytes) TB", locale: locale)
            }
            return String(localized: "\(number) GB", locale: locale)
        case .megatransfersPerSecond: return String(localized: "\(number) MT/s", locale: locale)
        case .watts: return String(localized: "\(number) W", locale: locale)
        case .framesPerSecond: return String(localized: "\(number) FPS", locale: locale)
        case .benchmark(let unit): return "\(number) \(unit)"
        }
    }
}

// invalidMinimum differs from no criterion: malformed input must remain visible
// and restrictive until corrected, rather than silently removing the requirement.
enum FilterCriterion: Equatable {
    case choices(Set<FilterChoiceValue>)
    case minimum(Double)
    case invalidMinimum
    case flag
}

enum FilterControl: Equatable {
    case choices
    case minimum(FilterUnit)
    case flag
}

struct FilterChoice: Identifiable {
    let value: FilterChoiceValue
    // Text used as the visible title or control label for this value.
    let title: String
    // Identifies this value within its owning collection or stored snapshot.
    var id: FilterChoiceValue { value }
}

struct FilterFacet: Identifiable {
    // Identifies this value within its owning collection or stored snapshot.
    let id: FilterID
    // Text used as the visible title or control label for this value.
    let title: LocalizedStringResource
    let control: FilterControl
    let choices: [FilterChoice]
    // Unit that explains how the associated numeric values should be read.
    let unit: FilterUnit?
    let explanation: LocalizedStringResource?
    let maximum: Double?
}

/// Extractors read typed source data. They never parse product descriptions or
/// own editable domain state. Each supported operation has its own value type.
struct FilterDefinition<Item> {
    enum Attribute {
        case choices(unit: FilterUnit?, value: (Item) -> FilterChoiceValue?)
        case multipleChoices(unit: FilterUnit?, values: (Item) -> [FilterChoiceValue])
        case minimum(unit: FilterUnit, value: (Item) -> Double?)
        case flag(value: (Item) -> Bool)
    }

    // Identifies this value within its owning collection or stored snapshot.
    let id: FilterID
    // Text used as the visible title or control label for this value.
    let title: LocalizedStringResource
    let attribute: Attribute
    var explanation: LocalizedStringResource? = nil

    // Build available controls and choices from the full input collection; missing attributes are omitted,
    // not invented.
    func facet(in items: [Item], locale: Locale) -> FilterFacet {
        switch attribute {
        case .choices(let unit, let extract):
            // compactMap omits unknown attributes; Set removes duplicates. These are
            // available choices from source data, not guesses extracted from display names.
            let values = Set(items.compactMap(extract)).sorted { $0.precedes($1, unit: unit, locale: locale) }
            return FilterFacet(id: id, title: title, control: .choices,
                choices: values.map { FilterChoice(value: $0, title: $0.label(unit: unit, locale: locale)) }, unit: unit, explanation: explanation, maximum: nil)
        case .multipleChoices(let unit, let extract):
            // Flatten all documented choices from each item before deduplicating; one CPU can support
            // multiple memory generations.
            let values = Set(items.flatMap(extract)).sorted { $0.precedes($1, unit: unit, locale: locale) }
            return FilterFacet(id: id, title: title, control: .choices,
                choices: values.map { FilterChoice(value: $0, title: $0.label(unit: unit, locale: locale)) }, unit: unit, explanation: explanation, maximum: nil)
        case .minimum(let unit, let extract):
            return FilterFacet(id: id, title: title, control: .minimum(unit), choices: [], unit: unit, explanation: explanation,
                maximum: items.compactMap(extract).filter { $0.isFinite && $0 >= 0 }.max())
        case .flag:
            return FilterFacet(id: id, title: title, control: .flag, choices: [], unit: nil, explanation: explanation, maximum: nil)
        }
    }

    // Apply typed criteria to the extracted source attributes; unknown or unsupported requirements do not
    // silently pass.
    func matches(_ item: Item, criterion: FilterCriterion) -> Bool {
        switch (attribute, criterion) {
        case (.choices(_, let extract), .choices(let selected)):
            return selected.isEmpty || extract(item).map(selected.contains) == true
        case (.multipleChoices(_, let extract), .choices(let selected)):
            // One CPU can support DDR4 and DDR5 on different motherboards.
            // An empty choice set is unrestricted; otherwise at least one documented item value must belong
            // to the selected set.
            return selected.isEmpty || extract(item).contains(where: selected.contains)
        // A selected minimum is a real requirement. Missing or non-finite source
        // values cannot satisfy it, even if their display label looks like a number.
        case (.minimum(_, let extract), .minimum(let minimum)):
            guard minimum.isFinite, minimum >= 0, let value = extract(item), value.isFinite else { return false }
            return value >= minimum
        case (.flag(let extract), .flag): return extract(item)
        default: return false
        }
    }
}

enum FilterEngine {
    // Apply typed criteria to the extracted source attributes; unknown or unsupported requirements do not
    // silently pass.
    /// OR within a categorical group; AND across groups. Missing attributes
    /// never satisfy a requirement. Removed capabilities stay restrictive.
    static func matches<Item>(_ item: Item, definitions: [FilterDefinition<Item>],
                              criteria: [FilterID: FilterCriterion]) -> Bool {
        // Every active group must match. The individual choice extractor handles OR within a single group.
        criteria.allSatisfy { id, criterion in
            // No checked choices means no restriction for this group. Otherwise, an
            // unavailable definition returns false so removing a capability cannot broaden results.
            if case .choices(let selected) = criterion, selected.isEmpty { return true }
            return definitions.first { $0.id == id }?.matches(item, criterion: criterion) == true
        }
    }

    // Parse the complete localized input, preserving invalid text as a restrictive criterion instead of
    // clearing it.
    /// Accept a locale decimal separator, without grouping or partial parsing.
    /// Invalid input remains an explicit criterion until corrected or cleared.
    static func minimum(_ text: String, locale: Locale) -> FilterCriterion? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let decimal = locale.decimalSeparator ?? "."
        // Read back the localized decimal digits that our formatter can emit.
        // Restrict normalization to decimal digits, not arbitrary numeric glyphs.
        let digits = trimmed.map { character in
            if character.unicodeScalars.allSatisfy({ CharacterSet.decimalDigits.contains($0) }),
               let value = character.wholeNumberValue {
                return String(value)
            }
            return String(character)
        }.joined()
        // Normalize only the locale’s decimal separator after digit handling; the original edit text stays
        // in the view model.
        let normalized = digits.replacingOccurrences(of: decimal, with: ".")
        guard let value = Double(normalized), value.isFinite, value >= 0 else { return .invalidMinimum }
        return .minimum(value)
    }
}
