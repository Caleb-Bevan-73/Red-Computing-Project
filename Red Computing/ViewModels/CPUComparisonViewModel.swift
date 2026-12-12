// Owns CPU comparison presentation. Chart scope and searchable rankings remain independent.
// Prepare CPU studies, chart points, rankings, selection, and search results for the interface.
// Loading and display state stay here; bundled record validation remains in the data model.

import Foundation
import Observation

// Observation makes properties read by a view participate in its automatic UI updates.
@MainActor
@Observable
final class CPUComparisonViewModel {
    var mode: CPUWorkload = .gaming {
        didSet {
            guard mode != oldValue else { return }
            studyID = studies.first { $0.mode == mode }?.id ?? ""
        }
    }
    // Stable reference to the study whose evidence is currently being interpreted.
    var studyID = "" { didSet { refresh() } }
    // Source catalog vendor name used for grouping and filtering.
    var vendor = "all" { didSet { refresh() } }
    // Category used to group this record and apply the appropriate presentation or matching rules.
    var category = "desktop" { didSet { refresh() } }
    // Lower release-year boundary of the chart/catalog scope.
    var earliestYear = 2008 { didSet { refresh() } }
    // Upper release-year boundary of the chart/catalog scope.
    var latestYear = 2026 { didSet { refresh() } }
    // Whether explicitly labeled estimated evidence participates in the current presentation.
    var includeEstimates = true { didSet { refresh() } }
    // User-entered search text, kept separate from the prepared records and active filter criteria.
    var query = "" { didSet { applySearch() } }
    var selectedCPU = ""
    // Number of catalog rows currently exposed before requesting another page.
    var catalogLimit = 40
    // A changed query or scope starts the rendered rankings at its first bounded page.
    var rankingLimit = 30
    private(set) var catalog: [CPURecord] = []
    private(set) var studies: [CPUStudy] = []
    private(set) var plottedResults: [CPUComparisonPoint] = []
    private(set) var rankedResults: [CPUComparisonPoint] = []
    private(set) var visibleCatalog: [CPURecord] = []
    // Number matching text before the remaining filter criteria narrow the visible list.
    private(set) var textMatchCount = 0
    // Readable load-failure state; nil means there is no currently published loading error.
    private(set) var loadError: String?
    private(set) var isLoading = false
    let sourceNotice = CPUDataNotice.text
    private var didLoad = false
    // Implementation dependency or cache excluded from Observation-driven view invalidation.
    @ObservationIgnored private var measurements: [CPUMeasurement] = []
    // Prepared search records, kept aligned with their original domain values.
    @ObservationIgnored private var records: [SearchRecord<CPURecord>] = []
    // Implementation dependency or cache excluded from Observation-driven view invalidation.
    @ObservationIgnored private var cpuByID: [String: CPURecord] = [:]
    // Implementation dependency or cache excluded from Observation-driven view invalidation.
    @ObservationIgnored private var scopedCatalog: [CPURecord] = []
    // Locale used by this presentation or matching operation; raw record identifiers are not localized.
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

    // Load the shared CPU dataset once, suppress overlapping reads, and leave failed loading eligible for
    // an explicit retry.
    func loadIfNeeded() async {
        // A view can request loading again after navigation or body reconstruction.
        // Suppress overlapping reads and preserve controls after the first successful install.
        guard !didLoad, !isLoading else { return }
        // Publish loading before awaiting the data actor so another appearance cannot start an overlapping
        // request.
        isLoading = true
        // Clear the busy indicator on both success and failure, leaving a failed attempt eligible for
        // retry.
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

    // Clear the load feedback and request loading again through the existing guarded loading path.
    func retry() async {
        loadError = nil
        await loadIfNeeded()
    }

    // Install source arrays and lookup caches before changing observed study state that triggers derived
    // refreshes.
    private func install(_ data: CPUComparisonDataset) {
        catalog = data.catalog
        studies = data.studies
        measurements = data.measurements
        // Build the CPU join lookup before changing studyID, whose observer will immediately recompute
        // presentation.
        cpuByID = Dictionary(data.catalog.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        prepareSearch()
        didLoad = true
        // Install source arrays and lookup/search caches before this observed property
        // triggers refresh. Initial highlighting below can then use the resulting scoped points.
        studyID = studies.first { $0.mode == mode }?.id ?? ""
        selectedCPU = plottedResults.first?.cpu.id ?? catalog.first?.id ?? ""
    }

    // Reprepare localized search and filter presentation only when the locale actually changes.
    func updateLocale(_ locale: Locale) {
        guard self.locale.identifier != locale.identifier else { return }
        self.locale = Locale(identifier: locale.identifier)
        prepareSearch()
        refresh()
    }

    // Normalize approved CPU search fields once for the current catalog and locale.
    private func prepareSearch() {
        records = catalog.map { SearchRecord($0, primary: [$0.name, $0.id],
            fields: [$0.detail, $0.socket ?? "", $0.memory ?? ""], locale: locale) }
    }

    // Restore the model's scope/filter defaults while keeping its explicit search and selection behavior
    // centralized.
    func resetFilters() {
        vendor = "all"
        category = "desktop"
        earliestYear = 2008
        latestYear = 2026
        includeEstimates = true
        filters.reset()
        // Search and highlighted hardware remain the user's explicit choices.
    }

    // Rebuild dependent chart/catalog/ranking presentation from the selected study and current scope.
    private func refresh() {
        // Build the hardware scope independently of query/minimum criteria. These
        // comparisons also make an inverted year range empty without constructing an invalid range.
        scopedCatalog = catalog.filter {
            (vendor == "all" || $0.vendor == vendor) && (category == "all" || $0.category == category)
                && $0.year >= earliestYear && $0.year <= latestYear
        }
        // Prepare the hardware-scope membership set independently of rankings text and minimum criteria.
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

    // Apply ranking text and criteria to prepared records without changing the source study's measurements.
    private func applySearch() {
        let query = SearchQuery(query, locale: locale)
        let ids = Set(records.filter { $0.matches(query) }.map { $0.item.id })
        // Narrow the already ordered measurements for ranking only; the underlying chart data is left
        // intact.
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
