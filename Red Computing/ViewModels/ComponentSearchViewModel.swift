// Combines category search, typed filters, and cached compatibility checks for candidate browsing.
// Prepare and page the product options for one build category.
// Search and filters reuse the prepared compatibility results until their inputs change.

import Foundation
import Observation

// Observation makes properties read by a view participate in its automatic UI updates.
@MainActor
@Observable
final class ComponentSearchViewModel {
    // Typed category that selects the applicable component or presentation path.
    let kind: PartKind
    let workspace: MyBuildsViewModel
    // User-entered search text, kept separate from the prepared records and active filter criteria.
    var query = "" { didSet { applySearch() } }
    // Shared filter presentation state used by both active summaries and editing controls.
    let filters = FilterViewModel()
    var hideKnownIncompatible: Bool {
        get { filters.isEnabled(.hideKnownIncompatible) }
        set { filters.setEnabled(newValue, for: .hideKnownIncompatible) }
    }
    // Typed source extractors defining the filter capabilities available to this screen.
    @ObservationIgnored private let filterDefinitions: [FilterDefinition<PartOption>]
    // Results published for the current query, selection, or filter state.
    private(set) var results: [PartOption] = []
    // Number matching text before the remaining filter criteria narrow the visible list.
    private(set) var textMatchCount = 0
    private(set) var totalCount = 0
    // Maximum number of matching rows currently exposed by the paged browser.
    private(set) var resultLimit = 30
    // Only the currently exposed page of results; additional matching records remain available.
    var visibleResults: [PartOption] { Array(results.prefix(resultLimit)) }
    var hasMoreResults: Bool { resultLimit < results.count }

    // Expose another bounded batch of matching options without changing query, filters, or the selected
    // product.
    func showMoreResults() { resultLimit = min(results.count, resultLimit + 30) }
    // Locale used by this presentation or matching operation; raw record identifiers are not localized.
    @ObservationIgnored private var locale: Locale
    // Prepared search records, kept aligned with their original domain values.
    @ObservationIgnored private var records: [SearchRecord<Part>] = []
    // Implementation dependency or cache excluded from Observation-driven view invalidation.
    @ObservationIgnored private var options: [String: PartOption] = [:]
    // Prepared category-and-ID lookup reused instead of repeatedly scanning the entire catalog.
    @ObservationIgnored private var catalogIndex = BuildCompatibility.CatalogIndex([])
    // Catalog snapshot used to detect when prepared browsing data needs rebuilding.
    @ObservationIgnored private var indexedCatalog: [Part]?
    // Configuration snapshot used to detect when compatibility checks have become stale.
    @ObservationIgnored private var checkedConfiguration: BuildConfiguration?
    // Implementation dependency or cache excluded from Observation-driven view invalidation.
    @ObservationIgnored private let evaluate: @MainActor (Part, BuildConfiguration, BuildCompatibility.CatalogIndex) -> [CompatibilityCheck]

    // Inject category, workspace, locale, and evaluation behavior so prepared search and compatibility can
    // be tested separately.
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

    // Rebuild only the prepared inputs whose catalog, locale, or configuration actually changed.
    /// Configuration is an immutable invalidation key, not another editable draft.
    func synchronize(locale: Locale) {
        let locale = Locale(identifier: locale.identifier)
        let catalog = workspace.catalogParts
        // Compare source values before rebuilding prepared records or compatibility checks.
        let sourceChanged = indexedCatalog != catalog
        let localeChanged = self.locale.identifier != locale.identifier
        let configuration = workspace.configuration
        if sourceChanged || localeChanged {
            self.locale = Locale(identifier: locale.identifier)
            records = catalog.filter { $0.kind == kind }.map { SearchAdapters.component($0, locale: locale) }
        }
        if sourceChanged { catalogIndex = BuildCompatibility.CatalogIndex(catalog) }
        // Typing changes result matching only. Recheck compatibility only when its actual inputs change.
        // Re-evaluate candidate compatibility only when hardware inputs changed; typing alone must not run
        // the full check set.
        if sourceChanged || checkedConfiguration != configuration {
            options = [:]
            for record in records {
                let part = record.item
                options[part.id] = PartOption(part: part, checks: evaluate(part, configuration, catalogIndex))
            }
            // Remember the exact configuration that produced these cached options for the next
            // synchronization.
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

    // Match the current query against prepared records, then apply typed criteria to their cached options.
    private func applySearch(resetPage: Bool = true) {
        if resetPage { resultLimit = 30 }
        let matches = LocalSearch.results(records, query: SearchQuery(query, locale: locale))
        // Report text-only matches separately so the filter UI can explain the additional narrowing.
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

    // Let the live workspace revalidate the choice, then synchronize the browser with the resulting
    // configuration.
    func select(_ id: String) {
        // Browsing results may be older than the editor. The workspace revalidates
        // the selection against its current configuration before accepting any change.
        workspace.select(id, for: kind)
        synchronize(locale: locale)
    }
}
