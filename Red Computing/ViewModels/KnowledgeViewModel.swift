// Prepares the searchable learning library and its article selection state.
// Prepare article search results, topic groups, filter facets, and result counts.
// The original library remains intact while the current query and criteria produce visible results.

import Foundation
import Observation

// Observation makes properties read by a view participate in its automatic UI updates.
@MainActor
@Observable
final class KnowledgeViewModel {
    // User-entered search text, kept separate from the prepared records and active filter criteria.
    var query = "" { didSet { applySearch() } }
    // Shared filter presentation state used by both active summaries and editing controls.
    let filters = FilterViewModel()
    // Number matching text before the remaining filter criteria narrow the visible list.
    private(set) var textMatchCount = 0
    private(set) var articles: [GuideArticle] = []
    private(set) var libraryIsEmpty = true
    private(set) var totalCount = 0
    private(set) var topics: [GuideTopic] = []
    var isSearching: Bool { !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || filters.activeCount > 0 }
    // Implementation dependency or cache excluded from Observation-driven view invalidation.
    @ObservationIgnored private var library: [GuideArticle]
    // Locale used by this presentation or matching operation; raw record identifiers are not localized.
    @ObservationIgnored private var locale: Locale
    // Prepared search records, kept aligned with their original domain values.
    @ObservationIgnored private var records: [SearchRecord<GuideArticle>] = []

    // Retain the supplied library and locale, connect filter changes, and prepare the initial search
    // records.
    convenience init() { self.init(library: GuideArticle.library) }

    // Retain the supplied library and locale, connect filter changes, and prepare the initial search
    // records.
    init(library: [GuideArticle], locale: Locale = .current) {
        self.library = library
        self.locale = Locale(identifier: locale.identifier)
        filters.onChange = { [weak self] in self?.applySearch() }
        prepare()
    }

    // Replace the content source and rebuild derived search/topic data without inventing new article
    // identities.
    func replaceLibrary(_ library: [GuideArticle]) {
        guard self.library != library else { return }
        self.library = library
        prepare()
    }

    // Reprepare locale-dependent lookup data when locale changes rather than rewriting displayed article
    // text.
    func updateLocale(_ locale: Locale) {
        guard self.locale.identifier != locale.identifier else { return }
        self.locale = Locale(identifier: locale.identifier)
        prepare()
    }

    // Normalize searchable fields and derive filter choices from the original library before applying the
    // query.
    private func prepare() {
        // Rebuild normalized documents when library or locale changes, not for each
        // keystroke. Derive category choices from the whole library before applying search.
        records = library.map { SearchAdapters.article($0, locale: locale) }
        filters.synchronize(FilterAdapters.articles.map { $0.facet(in: library, locale: locale) }, locale: locale)
        libraryIsEmpty = library.isEmpty
        totalCount = library.count
        applySearch()
    }

    // Update text-match counts, filtered articles, and visible topic groups from the retained source
    // library.
    private func applySearch() {
        let matches = LocalSearch.results(records, query: SearchQuery(query, locale: locale))
        // Keep the text-only count distinct from filtered results so the view can
        // explain whether search found nothing or category requirements excluded matches.
        textMatchCount = matches.count
        articles = matches.filter { FilterEngine.matches($0, definitions: FilterAdapters.articles, criteria: filters.criteria) }
        // This is topic presentation order, not a change to article category metadata.
        // The grouping below folds legacy categories into the expanded table of contents.
        let ordered = ["Buying parts new", "Buying parts used", "PC building essentials", "CPUs", "GPUs", "RAM", "Motherboards", "Cases", "Storage and power", "Peripherals and displays", "PC terms"]
        let grouped = Dictionary(grouping: articles) { article in
            switch article.category {
            case "BUILD ESSENTIALS": "PC building essentials"
            case "PERFORMANCE", "TECHNOLOGY": "GPUs"
            default: article.category
            }
        }
        let categories = Set(grouped.keys)
        // Show populated preferred topics first, then any newly authored categories in
        // a stable fallback order so adding content cannot silently hide it.
        let names = ordered.filter { categories.contains($0) } + categories.subtracting(ordered).sorted()
        topics = names.map { category in GuideTopic(id: category, articles: grouped[category] ?? []) }
    }
}
