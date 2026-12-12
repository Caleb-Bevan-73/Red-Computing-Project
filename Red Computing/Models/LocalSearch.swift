// Prepares searchable fields and ranks matches while preserving the original order of ties.
// Prepare normalized lookup text and rank matches without replacing visible labels.
// Ranking uses stable buckets, preserving source order when two records have equal relevance.

import Foundation

/// Display strings are never replaced by these internal, locale-specific values.
nonisolated enum SearchText {
    // Fold case, accents, width variants, and repeated whitespace into a lookup-only representation.
    static func normalize(_ text: String, locale: Locale) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: locale)
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}

nonisolated struct SearchQuery {
    let phrase: String
    let terms: [String]

    // Prepare normalized lookup fields once so each keystroke can match them without repeating source
    // preparation.
    init(_ text: String, locale: Locale) {
        phrase = SearchText.normalize(text, locale: locale)
        // Split the normalized phrase into independent required terms rather than requiring one
        // uninterrupted substring.
        terms = phrase.split(separator: " ").map(String.init)
    }

    var isEmpty: Bool { terms.isEmpty }
}

/// One item and its prepared fields cannot drift out of alignment.
nonisolated struct SearchRecord<Item> {
    let item: Item
    private let primary: [String]
    private let fields: [String]

    // Prepare normalized lookup fields once so each keystroke can match them without repeating source
    // preparation.
    init(_ item: Item, primary: [String], fields: [String], locale: Locale) {
        self.item = item
        self.primary = primary.map { SearchText.normalize($0, locale: locale) }
        // Primary fields participate in broad matching too; keeping them separately also allows relevance
        // prioritization.
        self.fields = self.primary + fields.map { SearchText.normalize($0, locale: locale) }
    }

    // Require every search term to appear in at least one approved field; terms may match different fields.
    /// Requires every query term, but allows different terms to match different approved fields.
    func matches(_ query: SearchQuery) -> Bool {
        query.terms.allSatisfy { term in fields.contains { $0.contains(term) } }
    }

    // Return a small ranking bucket only after all terms match; nil means this item is not a result.
    func relevance(to query: SearchQuery) -> Int? {
        guard matches(query) else { return nil }
        // A complete primary-field match ranks first, then a primary substring, then
        // matches across broader fields. Every bucket has already satisfied all query terms.
        if query.isEmpty || primary.contains(query.phrase) { return 0 }
        if primary.contains(where: { $0.hasPrefix(query.phrase) || $0.contains(query.phrase) }) { return 1 }
        return 2
    }
}

nonisolated enum LocalSearch {
    // Preserve input order within exact, primary-field, and broader-field matches rather than repeatedly
    // sorting ties.
    static func results<Item>(_ records: [SearchRecord<Item>], query: SearchQuery) -> [Item] {
        guard !query.isEmpty else { return records.map(\.item) }
        // Three stable buckets avoid sorting and preserve source order for ties.
        var exact: [Item] = []
        var primary: [Item] = []
        var broader: [Item] = []
        for record in records {
            switch record.relevance(to: query) {
            case .some(0): exact.append(record.item)
            case .some(1): primary.append(record.item)
            case .some: broader.append(record.item)
            case .none: break
            }
        }
        // Concatenate the stable relevance buckets in priority order without changing the source items
        // themselves.
        return exact + primary + broader
    }
}
