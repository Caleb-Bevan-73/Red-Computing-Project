// Searches saved configuration snapshots independently of changes to the open draft.
// Prepare saved-build search records using the current catalog's readable selection names.
// Refreshing the source rebuilds lookup records while preserving the user's query.

import Foundation
import Observation

// Observation makes properties read by a view participate in its automatic UI updates.
@MainActor
@Observable
final class SavedBuildSearchViewModel {
    // User-entered search text, kept separate from the prepared records and active filter criteria.
    var query = "" { didSet { applySearch() } }
    // Results published for the current query, selection, or filter state.
    private(set) var results: [SavedBuildSearchRow] = []
    // Implementation dependency or cache excluded from Observation-driven view invalidation.
    @ObservationIgnored private var builds: [SavedBuild] = []
    // Implementation dependency or cache excluded from Observation-driven view invalidation.
    @ObservationIgnored private var catalog: [Part] = []
    // Locale used by this presentation or matching operation; raw record identifiers are not localized.
    @ObservationIgnored private var locale = Locale.current
    // Prepared search records, kept aligned with their original domain values.
    @ObservationIgnored private var records: [SearchRecord<SavedBuildSearchRow>] = []

    // Rebuild named-build lookup rows from the latest builds, catalog names, and locale, then reapply the
    // query.
    func synchronize(builds: [SavedBuild], catalog: [Part], locale: Locale) {
        let locale = Locale(identifier: locale.identifier)
        // Search depends on saved snapshots, catalog names, and locale. The open draft
        // is deliberately absent from this invalidation key until it is saved.
        guard self.builds != builds || self.catalog != catalog || self.locale.identifier != locale.identifier else { return }
        self.builds = builds
        self.catalog = catalog
        self.locale = locale
        // Prepare one lookup for the entire batch so resolving every saved build's
        // component names does not repeatedly scan the full catalog.
        let lookup = SearchAdapters.catalogLookup(catalog)
        records = builds.map { SearchAdapters.savedBuild($0, catalog: lookup, locale: locale) }
        applySearch()
    }

    // Publish the matching original saved-build rows using prepared text records.
    private func applySearch() {
        results = LocalSearch.results(records, query: SearchQuery(query, locale: locale))
    }
}
