// Combines category search, typed filters, and cached compatibility checks for candidate browsing.

import Foundation
import Observation

@MainActor
@Observable
final class ComponentSearchViewModel {
    let kind: PartKind
    let workspace: MyBuildsViewModel
    var query = "" { didSet { applySearch() } }
    let filters = FilterViewModel()
    var hideKnownIncompatible: Bool {
        get { filters.isEnabled(.hideKnownIncompatible) }
        set { filters.setEnabled(newValue, for: .hideKnownIncompatible) }
    }
    @ObservationIgnored private let filterDefinitions: [FilterDefinition<PartOption>]
    private(set) var results: [PartOption] = []
    private(set) var textMatchCount = 0
    private(set) var totalCount = 0
    private(set) var resultLimit = 30
    var visibleResults: [PartOption] { Array(results.prefix(resultLimit)) }
    var hasMoreResults: Bool { resultLimit < results.count }

    func showMoreResults() { resultLimit = min(results.count, resultLimit + 30) }
    @ObservationIgnored private var locale: Locale
    @ObservationIgnored private var records: [SearchRecord<Part>] = []
    @ObservationIgnored private var options: [String: PartOption] = [:]
    @ObservationIgnored private var catalogIndex = BuildCompatibility.CatalogIndex([])
    @ObservationIgnored private var indexedCatalog: [Part]?
    @ObservationIgnored private var checkedConfiguration: BuildConfiguration?
    @ObservationIgnored private let evaluate: @MainActor (Part, BuildConfiguration, BuildCompatibility.CatalogIndex) -> [CompatibilityCheck]

    init(kind: PartKind, workspace: MyBuildsViewModel, locale: Locale = .current, prepareImmediately: Bool = true,
         evaluate: @escaping @MainActor (Part, BuildConfiguration, BuildCompatibility.CatalogIndex) -> [CompatibilityCheck] = {
             BuildCompatibility.checks(for: $0, in: $1, catalog: $2)
         }) {
        filterDefinitions = FilterAdapters.components(kind)
        self.kind = kind
        self.workspace = workspace
        self.locale = Locale(identifier: locale.identifier)
        self.evaluate = evaluate
        filters.onChange = { [weak self] in self?.applySearch() }
        if prepareImmediately { synchronize(locale: locale) }
    }

    /// Configuration is an immutable invalidation key, not another editable draft.
    func synchronize(locale: Locale) {
        let locale = Locale(identifier: locale.identifier)
        let catalog = workspace.catalogParts
        let sourceChanged = indexedCatalog != catalog
        let localeChanged = self.locale.identifier != locale.identifier
        let configuration = workspace.configuration
        if sourceChanged || localeChanged {
            self.locale = Locale(identifier: locale.identifier)
            records = catalog.filter { $0.kind == kind }.map { SearchAdapters.component($0, locale: locale) }
        }
        if sourceChanged { catalogIndex = BuildCompatibility.CatalogIndex(catalog) }
        // Typing changes result matching only. Recheck compatibility only when its actual inputs change.
        if sourceChanged || checkedConfiguration != configuration {
            options = [:]
            for record in records {
                let part = record.item
                options[part.id] = PartOption(part: part, checks: evaluate(part, configuration, catalogIndex))
            }
            checkedConfiguration = configuration
        }
        if sourceChanged || localeChanged {
            // Derive available filter choices from the full category, not the current
            // search results. Typing a query must not make the filter's own options disappear.
            let baseOptions = records.compactMap { options[$0.item.id] }
            filters.synchronize(filterDefinitions.map { $0.facet(in: baseOptions, locale: locale) }, locale: locale)
        }
        indexedCatalog = catalog
        totalCount = records.count
        applySearch(resetPage: sourceChanged || localeChanged)
    }

    private func applySearch(resetPage: Bool = true) {
        if resetPage { resultLimit = 30 }
        let matches = LocalSearch.results(records, query: SearchQuery(query, locale: locale))
        textMatchCount = matches.count
        results = matches.compactMap { options[$0.id] }.filter {
            FilterEngine.matches($0, definitions: filterDefinitions, criteria: filters.criteria)
        }
    }

    var hiddenSelection: String? {
        let id = workspace.configuration[kind]
        guard !id.isEmpty, !results.contains(where: { $0.id == id }) else { return nil }
        return workspace.selectedPart(for: kind)?.name ?? String(localized: "Unavailable component: \(id)")
    }

    func select(_ id: String) {
        // Browsing results may be older than the editor. The workspace revalidates
        // the selection against its current configuration before accepting any change.
        workspace.select(id, for: kind)
        synchronize(locale: locale)
    }
}
