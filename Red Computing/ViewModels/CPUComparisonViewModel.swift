// Owns CPU comparison presentation. Chart scope and searchable rankings remain independent.

import Foundation
import Observation

@MainActor
@Observable
final class CPUComparisonViewModel {
    var mode: CPUWorkload = .gaming {
        didSet {
            guard mode != oldValue else { return }
            studyID = studies.first { $0.mode == mode }?.id ?? ""
        }
    }
    var studyID = "" { didSet { refresh() } }
    var vendor = "all" { didSet { refresh() } }
    var category = "desktop" { didSet { refresh() } }
    var earliestYear = 2008 { didSet { refresh() } }
    var latestYear = 2026 { didSet { refresh() } }
    var includeEstimates = true { didSet { refresh() } }
    var query = "" { didSet { applySearch() } }
    var selectedCPU = ""
    var catalogLimit = 40
    var rankingLimit = 30
    private(set) var catalog: [CPURecord] = []
    private(set) var studies: [CPUStudy] = []
    private(set) var plottedResults: [CPUComparisonPoint] = []
    private(set) var rankedResults: [CPUComparisonPoint] = []
    private(set) var visibleCatalog: [CPURecord] = []
    private(set) var textMatchCount = 0
    private(set) var loadError: String?
    private(set) var isLoading = false
    let sourceNotice = CPUDataNotice.text
    private var didLoad = false
    @ObservationIgnored private var measurements: [CPUMeasurement] = []
    @ObservationIgnored private var records: [SearchRecord<CPURecord>] = []
    @ObservationIgnored private var cpuByID: [String: CPURecord] = [:]
    @ObservationIgnored private var scopedCatalog: [CPURecord] = []
    @ObservationIgnored private var locale = Locale.current
    private var studyFilters: [String: FilterViewModel] = [:]

    static let definitions: [FilterDefinition<CPUComparisonPoint>] = [
        FilterDefinition(id: .minimumBenchmark, title: "Minimum benchmark value",
                         attribute: .minimum(unit: .benchmark("Index"), value: { $0.measurement.value }))
    ]

    // Keep thresholds with their study, even though every study displays Index.
    // Two studies using 100 as a reference still describe different scales and workloads.
    var filters: FilterViewModel {
        if let filters = studyFilters[studyID] { return filters }
        let filters = FilterViewModel()
        filters.onChange = { [weak self] in self?.applySearch() }
        studyFilters[studyID] = filters
        return filters
    }
    var availableStudies: [CPUStudy] { studies.filter { $0.mode == mode } }
    var selectedStudy: CPUStudy? { studies.first { $0.id == studyID } }
    var selectedRecord: CPURecord? { cpuByID[selectedCPU] }
    var selectedResult: CPUComparisonPoint? { plottedResults.first { $0.cpu.id == selectedCPU } }
    var highlightIsHidden: Bool { selectedRecord != nil && !rankedResults.contains { $0.cpu.id == selectedCPU } }
    var chartMaximum: Double { max(1, (plottedResults.map { $0.measurement.value }.max() ?? 0) * 1.08) }
    var measuredCount: Int { plottedResults.filter { !$0.measurement.estimated }.count }
    var estimatedCount: Int { plottedResults.count - measuredCount }
    var catalogPage: [CPURecord] { Array(visibleCatalog.prefix(catalogLimit)) }
    var rankingsPage: [CPUComparisonPoint] { Array(rankedResults.prefix(rankingLimit)) }
    var unratedCount: Int { scopedCatalog.count - Set(plottedResults.map { $0.cpu.id }).count }

    init(category: String = "desktop") {
        self.category = category
    }

    init(data: CPUComparisonDataset) {
        install(data)
    }

    func loadIfNeeded() async {
        // A view can request loading again after navigation or body reconstruction.
        // Suppress overlapping reads and preserve controls after the first successful install.
        guard !didLoad, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let data = try await CPUDataStore.shared.load()
            install(data)
        } catch {
            // Failure does not set didLoad. Retry can clear this message and make another
            // attempt without constructing a new comparison owner or losing its presentation state.
            loadError = error.localizedDescription
        }
    }

    func retry() async {
        loadError = nil
        await loadIfNeeded()
    }

    private func install(_ data: CPUComparisonDataset) {
        catalog = data.catalog
        studies = data.studies
        measurements = data.measurements
        cpuByID = Dictionary(data.catalog.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        prepareSearch()
        didLoad = true
        // Install source arrays and lookup/search caches before this observed property
        // triggers refresh. Initial highlighting below can then use the resulting scoped points.
        studyID = studies.first { $0.mode == mode }?.id ?? ""
        selectedCPU = plottedResults.first?.cpu.id ?? catalog.first?.id ?? ""
    }

    func updateLocale(_ locale: Locale) {
        guard self.locale.identifier != locale.identifier else { return }
        self.locale = Locale(identifier: locale.identifier)
        prepareSearch()
        refresh()
    }

    private func prepareSearch() {
        records = catalog.map { SearchRecord($0, primary: [$0.name, $0.id],
            fields: [$0.detail, $0.socket ?? "", $0.memory ?? ""], locale: locale) }
    }

    func resetFilters() {
        vendor = "all"
        category = "desktop"
        earliestYear = 2008
        latestYear = 2026
        includeEstimates = true
        filters.reset()
        // Search and highlighted hardware remain the user's explicit choices.
    }

    private func refresh() {
        // Build the hardware scope independently of query/minimum criteria. These
        // comparisons also make an inverted year range empty without constructing an invalid range.
        scopedCatalog = catalog.filter {
            (vendor == "all" || $0.vendor == vendor) && (category == "all" || $0.category == category)
                && $0.year >= earliestYear && $0.year <= latestYear
        }
        let ids = Set(scopedCatalog.map(\.id))
        // Join included measurements to their scoped CPU record. A catalog-only CPU
        // has no invented zero score; deterministic ID ties preserve a stable ranking order.
        plottedResults = measurements.compactMap { measurement in
            guard measurement.studyID == studyID, ids.contains(measurement.cpuID),
                  includeEstimates || !measurement.estimated, let cpu = cpuByID[measurement.cpuID] else { return nil }
            return CPUComparisonPoint(cpu: cpu, measurement: measurement)
        }.sorted {
            $0.measurement.value == $1.measurement.value ? $0.id < $1.id : $0.measurement.value > $1.measurement.value
        }
        filters.synchronize(Self.definitions.map { $0.facet(in: plottedResults, locale: locale) }, locale: locale)
        applySearch()
    }

    private func applySearch() {
        let query = SearchQuery(query, locale: locale)
        let ids = Set(records.filter { $0.matches(query) }.map { $0.item.id })
        let textMatches = plottedResults.filter { ids.contains($0.cpu.id) }
        textMatchCount = textMatches.count
        // Refine the already ordered plot results without writing back to plottedResults
        // or selectedCPU. A hidden highlight remains an explicit user choice.
        rankedResults = textMatches.filter { FilterEngine.matches($0, definitions: Self.definitions, criteria: filters.criteria) }
        visibleCatalog = scopedCatalog.filter { ids.contains($0.id) }.sorted {
            $0.year == $1.year ? $0.name.localizedStandardCompare($1.name) == .orderedAscending : $0.year > $1.year
        }
        // A new search/scope starts pagination from its first page. The limits affect
        // rendered prefixes only; total counts and prepared matches still cover the complete result.
        catalogLimit = 40
        rankingLimit = 30
    }
}
