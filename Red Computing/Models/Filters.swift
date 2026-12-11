// Defines filter values and matching rules shared by component browsing and GPU rankings.

import Foundation

/// Stable capability identity, independent of localized labels or product IDs.
struct FilterID: RawRepresentable, Hashable, Sendable {
    let rawValue: String

    static let socket = Self(rawValue: "socket")
    static let memoryGeneration = Self(rawValue: "memory-generation")
    static let chipset = Self(rawValue: "chipset")
    static let capacity = Self(rawValue: "capacity")
    static let memorySpeed = Self(rawValue: "memory-speed")
    static let storageInterface = Self(rawValue: "storage-interface")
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

    static func specified(_ text: String) -> Self? {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : .text(text)
    }

    func precedes(_ other: Self, unit: FilterUnit?, locale: Locale) -> Bool {
        if case .integer(let first) = self, case .integer(let second) = other { return first < second }
        let comparison = label(unit: unit, locale: locale).compare(
            other.label(unit: unit, locale: locale), options: .numeric, locale: locale)
        return comparison == .orderedSame ? identifier < other.identifier : comparison == .orderedAscending
    }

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
    let title: String
    var id: FilterChoiceValue { value }
}

struct FilterFacet: Identifiable {
    let id: FilterID
    let title: LocalizedStringResource
    let control: FilterControl
    let choices: [FilterChoice]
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

    let id: FilterID
    let title: LocalizedStringResource
    let attribute: Attribute
    var explanation: LocalizedStringResource? = nil

    func facet(in items: [Item], locale: Locale) -> FilterFacet {
        switch attribute {
        case .choices(let unit, let extract):
            // compactMap omits unknown attributes; Set removes duplicates. These are
            // available choices from source data, not guesses extracted from display names.
            let values = Set(items.compactMap(extract)).sorted { $0.precedes($1, unit: unit, locale: locale) }
            return FilterFacet(id: id, title: title, control: .choices,
                choices: values.map { FilterChoice(value: $0, title: $0.label(unit: unit, locale: locale)) }, unit: unit, explanation: explanation, maximum: nil)
        case .multipleChoices(let unit, let extract):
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

    func matches(_ item: Item, criterion: FilterCriterion) -> Bool {
        switch (attribute, criterion) {
        case (.choices(_, let extract), .choices(let selected)):
            return selected.isEmpty || extract(item).map(selected.contains) == true
        case (.multipleChoices(_, let extract), .choices(let selected)):
            // One CPU can support DDR4 and DDR5 on different motherboards.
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
    /// OR within a categorical group; AND across groups. Missing attributes
    /// never satisfy a requirement. Removed capabilities stay restrictive.
    static func matches<Item>(_ item: Item, definitions: [FilterDefinition<Item>],
                              criteria: [FilterID: FilterCriterion]) -> Bool {
        criteria.allSatisfy { id, criterion in
            // No checked choices means no restriction for this group. Otherwise, an
            // unavailable definition returns false so removing a capability cannot broaden results.
            if case .choices(let selected) = criterion, selected.isEmpty { return true }
            return definitions.first { $0.id == id }?.matches(item, criterion: criterion) == true
        }
    }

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
        let normalized = digits.replacingOccurrences(of: decimal, with: ".")
        guard let value = Double(normalized), value.isFinite, value >= 0 else { return .invalidMinimum }
        return .minimum(value)
    }
}
