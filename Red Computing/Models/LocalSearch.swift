// Prepares searchable fields and ranks matches while preserving the original order of ties.

import Foundation

/// Display strings are never replaced by these internal, locale-specific values.
nonisolated enum SearchText {
    static func normalize(_ text: String, locale: Locale) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: locale)
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}

nonisolated struct SearchQuery {
    let phrase: String
    let terms: [String]

    init(_ text: String, locale: Locale) {
        phrase = SearchText.normalize(text, locale: locale)
        terms = phrase.split(separator: " ").map(String.init)
    }

    var isEmpty: Bool { terms.isEmpty }
}

/// One item and its prepared fields cannot drift out of alignment.
nonisolated struct SearchRecord<Item> {
    let item: Item
    private let primary: [String]
    private let fields: [String]

    init(_ item: Item, primary: [String], fields: [String], locale: Locale) {
        self.item = item
        self.primary = primary.map { SearchText.normalize($0, locale: locale) }
        self.fields = self.primary + fields.map { SearchText.normalize($0, locale: locale) }
    }

    /// Requires every query term, but allows different terms to match different approved fields.
    func matches(_ query: SearchQuery) -> Bool {
        query.terms.allSatisfy { term in fields.contains { $0.contains(term) } }
    }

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
        return exact + primary + broader
    }
}
