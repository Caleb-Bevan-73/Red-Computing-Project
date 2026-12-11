// Prepares the searchable learning library and its article selection state.

import Foundation
import Observation

@MainActor
@Observable
final class KnowledgeViewModel {
    var query = "" { didSet { applySearch() } }
    let filters = FilterViewModel()
    private(set) var textMatchCount = 0
    private(set) var articles: [GuideArticle] = []
    private(set) var libraryIsEmpty = true
    private(set) var totalCount = 0
    private(set) var topics: [GuideTopic] = []
    var isSearching: Bool { !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || filters.activeCount > 0 }
    @ObservationIgnored private var library: [GuideArticle]
    @ObservationIgnored private var locale: Locale
    @ObservationIgnored private var records: [SearchRecord<GuideArticle>] = []

    convenience init() { self.init(library: GuideArticle.library) }

    init(library: [GuideArticle], locale: Locale = .current) {
        self.library = library
        self.locale = Locale(identifier: locale.identifier)
        filters.onChange = { [weak self] in self?.applySearch() }
        prepare()
    }

    func replaceLibrary(_ library: [GuideArticle]) {
        guard self.library != library else { return }
        self.library = library
        prepare()
    }

    func updateLocale(_ locale: Locale) {
        guard self.locale.identifier != locale.identifier else { return }
        self.locale = Locale(identifier: locale.identifier)
        prepare()
    }

    private func prepare() {
        // Rebuild normalized documents when library or locale changes, not for each
        // keystroke. Derive category choices from the whole library before applying search.
        records = library.map { SearchAdapters.article($0, locale: locale) }
        filters.synchronize(FilterAdapters.articles.map { $0.facet(in: library, locale: locale) }, locale: locale)
        libraryIsEmpty = library.isEmpty
        totalCount = library.count
        applySearch()
    }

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
