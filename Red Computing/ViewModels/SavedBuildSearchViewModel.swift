import Foundation
import Observation

@MainActor
@Observable
final class SavedBuildSearchViewModel {
    var query = "" { didSet { applySearch() } }
    private(set) var results: [SavedBuildSearchRow] = []
    @ObservationIgnored private var builds: [SavedBuild] = []
    @ObservationIgnored private var catalog: [Part] = []
    @ObservationIgnored private var locale = Locale.current
    @ObservationIgnored private var records: [SearchRecord<SavedBuildSearchRow>] = []

    func synchronize(builds: [SavedBuild], catalog: [Part], locale: Locale) {
        let locale = Locale(identifier: locale.identifier)
        guard self.builds != builds || self.catalog != catalog || self.locale.identifier != locale.identifier else { return }
        self.builds = builds
        self.catalog = catalog
        self.locale = locale
        let lookup = SearchAdapters.catalogLookup(catalog)
        records = builds.map { SearchAdapters.savedBuild($0, catalog: lookup, locale: locale) }
        applySearch()
    }

    private func applySearch() {
        results = LocalSearch.results(records, query: SearchQuery(query, locale: locale))
    }
}
