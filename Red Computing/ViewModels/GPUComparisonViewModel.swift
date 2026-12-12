// Prepares GPU chart scope and ranked results while keeping study units and provenance distinct.
// Coordinate GPU study context, chart scope, selected evidence, and ranked search results.
// Chart scope is distinct from rankings search and minimum filters, preserving hidden selections.

import Foundation
import Observation

// Observation makes properties read by a view participate in its automatic UI updates.
@MainActor
@Observable
final class GPUComparisonViewModel {
    var mode: GPUWorkload = .raster {
        didSet {
            guard mode != oldValue else { return }
            studyID = mode == .raster ? defaultRasterStudyID : studies.first { $0.mode == mode }?.id ?? ""
            updateStudy()
        }
    }
    // Stable reference to the study whose evidence is currently being interpreted.
    var studyID: String = "raster-2022" {
        didSet { updateStudy() }
    }
    var resolution: String = "1440p" {
        didSet { refresh() }
    }
    var configuration: String = "Standard" {
        didSet { refresh() }
    }
    var selectedGPU: String = "" {
        didSet {
            // A GPU may have several measurements. Keep a measurement reference only
            // while it belongs to the selected GPU; changing hardware must clear the old line.
            if referencePoint?.gpu.id != selectedGPU { referencePointID = nil }
        }
    }
    // Identity of the selected measurement, distinct from the highlighted GPU product ID.
    var referencePointID: String?
    var referencePoint: GPUComparisonPoint? { plottedResults.first { $0.id == referencePointID } }

    // Retain the exact plotted measurement reference as well as the GPU product selection.
    func selectPoint(_ point: GPUComparisonPoint) {
        // Set hardware first because its observer can clear an old measurement ID.
        // Then install the precise result that the user tapped as the reference line.
        selectedGPU = point.gpu.id
        referencePointID = point.id
    }
    // Resolve gestures over coincident points through the model's deterministic selection policy.
    /// Cycles tied hits in stable ID order so every coincident measurement remains reachable.
    func selectOverlappingPoints(_ points: [GPUComparisonPoint]) {
        guard !points.isEmpty else { return }
        // Stable measurement-ID order lets repeated taps cycle through exact overlaps predictably.
        let ordered = points.sorted { $0.id < $1.id }
        if let index = ordered.firstIndex(where: { $0.id == referencePointID }) {
            // Modulo wraps the next selection back to the first tied point after the last one.
            selectPoint(ordered[(index + 1) % ordered.count])
        } else {
            selectPoint(ordered[0])
        }
    }

    // Accept finite nearby screen-point distances, then distinguish the closest hit from genuinely tied
    // hits.
    func selectNearestPoint(_ candidates: [(point: GPUComparisonPoint, distance: Double)]) {
        // Reject invalid geometry before comparing distances; NaN or negative distances must not win hit
        // testing.
        let valid = candidates.filter { $0.distance.isFinite && $0.distance >= 0 }
        // Distances arrive in screen points from the view's plot coordinates.
        // Ignore taps outside the 32-point hit radius instead of selecting a distant GPU.
        guard let nearest = valid.min(by: { $0.distance < $1.distance }), nearest.distance < 32 else { return }
        // Nearby points are not overlaps. Always honor the closest hit; only
        // cycle when candidates are indistinguishable at the tap location.
        // Use the small distance tolerance only to identify coincident hits, not to prefer a farther nearby
        // GPU.
        let tied = valid.filter { abs($0.distance - nearest.distance) < 0.001 }
        selectOverlappingPoints(tied.map(\.point))
    }

    var showDesktop = true { didSet { refresh() } }
    var showLaptop = false { didSet { refresh() } }
    var showWorkstation = false { didSet { refresh() } }
    var showAMD = true { didSet { refresh() } }
    var showNVIDIA = true { didSet { refresh() } }
    var showIntel = true { didSet { refresh() } }
    // Whether explicitly labeled estimated evidence participates in the current presentation.
    var includeEstimates = true { didSet { refresh() } }
    var manufacturerSummary: String {
        if showAMD && showNVIDIA && showIntel { return "All manufacturers" }
        let names = [(showAMD, "AMD"), (showNVIDIA, "NVIDIA"), (showIntel, "Intel")]
            .filter { $0.0 }.map { $0.1 }
        return names.isEmpty ? "No manufacturers selected" : names.joined(separator: ", ")
    }
    var estimatedCount: Int { plottedResults.filter { $0.measurement.estimated == true }.count }
    // User-entered search text, kept separate from the prepared records and active filter criteria.
    var query = "" { didSet { applySearch() } }
    private var studyFilters: [String: FilterViewModel] = [:]
    /// Thresholds belong to one study. An FPS threshold never becomes an index or CAD threshold.
    var filters: FilterViewModel {
        if let filters = studyFilters[studyID] { return filters }
        let filters = FilterViewModel()
        filters.onChange = { [weak self] in self?.applySearch() }
        // Cache the filter model under the study ID, so returning to a test restores
        // its own threshold. A weak callback avoids a view-model/filter reference cycle.
        studyFilters[studyID] = filters
        return filters
    }
    // Ranking results after applying the relevant search and filter requirements.
    private(set) var filteredResults: [GPUComparisonPoint] = []
    // Number matching text before the remaining filter criteria narrow the visible list.
    private(set) var textMatchCount = 0
    var highlightIsHidden: Bool {
        selectedRecord != nil && !filteredResults.contains { $0.gpu.id == selectedGPU }
    }
    // Locale used by this presentation or matching operation; raw record identifiers are not localized.
    @ObservationIgnored private var locale: Locale
    // Prepared search records, kept aligned with their original domain values.
    @ObservationIgnored private var records: [SearchRecord<GPURecord>] = []

    // Lower release-year boundary of the chart/catalog scope.
    var earliestYear = 2008 { didSet { refresh() } }
    // Upper release-year boundary of the chart/catalog scope.
    var latestYear = 2026 { didSet { refresh() } }
    // Whether the current catalog scope requires measured evidence.
    var measuredOnly = false { didSet { refresh() } }
    // Number of catalog rows currently exposed before requesting another page.
    // Reset only the exposed catalog page size after a new result calculation; the full prepared matches
    // are retained.
    var catalogLimit = 50

    private(set) var catalog: [GPURecord]
    private(set) var studies: [GPUStudy]
    private(set) var measurements: [GPUMeasurement]
    // Readable load-failure state; nil means there is no currently published loading error.
    let loadError: String?
    // Implementation dependency or cache excluded from Observation-driven view invalidation.
    @ObservationIgnored private var gpuByID: [String: GPURecord]

    private(set) var visibleCatalog: [GPURecord] = []
    private(set) var highlightOptions: [GPURecord] = []
    private(set) var plottedResults: [GPUComparisonPoint] = []
    private(set) var architectures: [String] = []
    // Prepared point positions used by chart hit testing instead of rebuilding them during gestures.
    private(set) var chartPositions: [String: Double] = [:]

    // Resolve a prepared horizontal position so gestures and rendered grouping use the same coordinate
    // mapping.
    func chartPosition(for point: GPUComparisonPoint) -> Double {
        chartPositions[point.id] ?? 0
    }
    private(set) var measuredGPUIDs: Set<String> = []
    private(set) var matchedCount = 0
    private(set) var unmeasuredCount = 0

    // Install a validated dataset or an explicit loading error and prepare the initial comparison
    // presentation.
    convenience init() {
        switch GPUComparisonDataset.bundled {
        case .success(let data):
            self.init(data: data)
        case .failure(let error):
            self.init(data: GPUComparisonDataset(catalog: [], studies: [], measurements: []),
                      loadError: error.localizedDescription)
        }
    }

    // Install a validated dataset or an explicit loading error and prepare the initial comparison
    // presentation.
    init(data: GPUComparisonDataset, loadError: String? = nil, locale: Locale = .current) {
        self.locale = Locale(identifier: locale.identifier)
        records = data.catalog.map { SearchAdapters.gpu($0, locale: locale) }
        catalog = data.catalog
        studies = data.studies
        measurements = data.measurements
        self.loadError = loadError
        gpuByID = Dictionary(uniqueKeysWithValues: data.catalog.map { ($0.id, $0) })
        studyID = defaultRasterStudyID
        mode = data.studies.first?.mode ?? .raster
        selectedGPU = data.catalog.first { $0.name == "GeForce RTX 4070 SUPER" }?.id
            ?? data.catalog.first?.id ?? ""
        updateStudy()
    }

    var defaultRasterStudyID: String {
        if studies.contains(where: { $0.id == "raster-average" }) { return "raster-average" }
        if studies.contains(where: { $0.id == "raster-current" }) { return "raster-current" }
        return studies.first?.id ?? ""
    }
    var unratedGPUs: [GPURecord] {
        // Keep product membership distinct from individual measurement IDs; one GPU may contribute multiple
        // records.
        let plottedIDs = Set(plottedResults.map { $0.gpu.id })
        return visibleCatalog.filter { !plottedIDs.contains($0.id) }
    }
    var variantCount: Int { catalog.filter { $0.aggregate != true }.count }
    var aggregateCount: Int { catalog.count - variantCount }
    var availableStudies: [GPUStudy] { studies.filter { $0.mode == mode } }
    var selectedStudy: GPUStudy? { studies.first { $0.id == studyID } }
    var noCategoriesSelected: Bool { !showDesktop && !showLaptop && !showWorkstation }
    var catalogPage: [GPURecord] { Array(visibleCatalog.prefix(catalogLimit)) }
    var selectedRecord: GPURecord? { gpuByID[selectedGPU] }
    var selectedResults: [GPUComparisonPoint] { plottedResults.filter { $0.gpu.id == selectedGPU } }
    var selectedGPUStudies: [GPUStudy] {
        let ids = Set(measurements.filter { $0.gpuID == selectedGPU }.map(\.studyID))
        return studies.filter { ids.contains($0.id) }
    }
    var chartMaximum: Double { max(1, (plottedResults.map { $0.measurement.value }.max() ?? 1) * 1.15) }

    // Check only desktop/laptop/workstation visibility; vendor, year, and rankings criteria are applied by
    // their own stages.
    func includes(_ gpu: GPURecord) -> Bool {
        switch gpu.category {
        case .desktop: showDesktop
        case .laptop: showLaptop
        case .workstation: showWorkstation
        }
    }

    // Change study context through one model method so dependent resolution and configuration stay
    // coherent.
    func selectStudy(_ study: GPUStudy) {
        mode = study.mode
        studyID = study.id
    }

    // Restore scope/filter defaults through the existing presentation model while retaining its deliberate
    // query/selection policy.
    /// Restores chart and ranking filters while retaining the search text and highlighted GPU.
    func resetFilters() {
        showDesktop = true
        showLaptop = false
        showWorkstation = false
        showAMD = true
        showNVIDIA = true
        showIntel = true
        includeEstimates = true
        filters.reset()
        earliestYear = 2008
        latestYear = 2026
        measuredOnly = false
    }

    // Reconcile selected study context with the available supported resolutions and configurations.
    /// Keeps resolution and rendering choices valid when switching between tests.
    private func updateStudy() {
        guard let study = selectedStudy else {
            refresh()
            return
        }
        if !study.resolutions.contains(resolution) {
            resolution = study.resolutions.first ?? ""
        }
        if !study.configurations.contains(configuration) {
            configuration = study.configurations.last ?? "Standard"
        }
        refresh()
    }

    // Recompute chart scope, highlights, and searchable ranking records from the current validated
    // evidence.
    /// Rebuilds chart data from study and hardware scope, then derives searchable rankings.
    private func refresh() {
        let matching = catalog.filter { gpu in
            includes(gpu)
                && ((gpu.vendor == "amd" && showAMD) || (gpu.vendor == "nvidia" && showNVIDIA) || (gpu.vendor == "intel" && showIntel))
                // Unknown launch years remain visible only with the full date range.
                && (gpu.year.map { (earliestYear...max(earliestYear, latestYear)).contains($0) }
                    ?? (earliestYear == 2008 && latestYear == 2026))

        }
        // Prepare constant-time membership checks for the hardware scope before joining its measurements.
        let matchingIDs = Set(matching.map(\.id))
        // Join only measurements with matching test conditions and in-scope hardware.
        // Missing results are omitted; no zero score or replacement benchmark is invented.
        plottedResults = measurements.compactMap { measurement in
            guard measurement.studyID == studyID,
                  measurement.resolution == resolution,
                  includeEstimates || measurement.estimated != true,
                  measurement.configuration == configuration,
                  matchingIDs.contains(measurement.gpuID),
                  let gpu = gpuByID[measurement.gpuID] else { return nil }
            return GPUComparisonPoint(gpu: gpu, measurement: measurement)
        }.sorted {
            if $0.measurement.value != $1.measurement.value {
                return $0.measurement.value > $1.measurement.value
            }
            return $0.id < $1.id
        }
        let plottedIDs = Set(plottedResults.map { $0.gpu.id })
        // Keep the highlighted GPU in the picker even when scope hides all its scores.
        // The user can see and change the retained selection instead of losing it silently.
        highlightOptions = catalog.filter { plottedIDs.contains($0.id) || $0.id == selectedGPU }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        measuredGPUIDs = Set(plottedResults.filter { $0.measurement.estimated != true }.map { $0.gpu.id })
        scopedCatalog = matching
        unmeasuredCount = matching.count - measuredGPUIDs.count
        // Use the earliest catalog release for each architecture, so later refreshes
        // and category filters do not make an older generation appear newer.
        // Derive architecture age from the full catalog so changing a scope does not rewrite generation
        // ordering.
        let releaseYears = Dictionary(grouping: catalog.filter { $0.aggregate != true }, by: \.architecture)
            .mapValues { $0.compactMap(\.year).min() ?? Int.min }
        // Use each visible architecture’s peak only as a secondary ordering key after its release year.
        let peakScores = Dictionary(grouping: plottedResults, by: { $0.gpu.architecture })
            .mapValues { $0.map { $0.measurement.value }.max() ?? 0 }
        architectures = peakScores.keys.sorted { left, right in
            let leftYear = releaseYears[left] ?? Int.min
            let rightYear = releaseYears[right] ?? Int.min
            if leftYear != rightYear { return leftYear > rightYear }
            let leftScore = peakScores[left] ?? 0
            let rightScore = peakScores[right] ?? 0
            if leftScore != rightScore { return leftScore > rightScore }
            return left < right
        }
        chartPositions = [:]
        for (column, architecture) in architectures.enumerated() {
            let points = plottedResults.filter { $0.gpu.architecture == architecture }
            // These points inherit descending score order from plottedResults. Advance
            // through contiguous clusters whose scores are close to the cluster's highest score.
            var start = 0
            while start < points.count {
                var end = start + 1
                // Spread identical and visually close scores without changing the Y axis.
                while end < points.count,
                      points[start].measurement.value - points[end].measurement.value < chartMaximum * 0.025 {
                    end += 1
                }
                // Use a stable ID order inside each near-score cluster before assigning horizontal offsets.
                let cluster = points[start..<end].sorted { $0.id < $1.id }
                // Cap neighbor spacing and total horizontal spread within the architecture's
                // column. For a single point, max(1, ...) avoids dividing by zero.
                // Bound both neighbor spacing and total spread so dense clusters remain within their
                // architecture column.
                let step = min(0.16, 0.72 / Double(max(1, cluster.count - 1)))
                for (index, point) in cluster.enumerated() {
                    // Subtract half the index range to center the cluster around its column.
                    // Only X changes here; each point's original performance value remains its Y coordinate.
                    chartPositions[point.id] = Double(column) + (Double(index) - Double(cluster.count - 1) / 2) * step
                }
                // Advance past the completed cluster; each point is positioned once within this
                // architecture.
                start = end
            }
        }
        if !plottedResults.contains(where: { $0.id == referencePointID }) { referencePointID = nil }
        filters.synchronize(FilterAdapters.comparison(unit: selectedStudy?.unit ?? "Score")
            .map { $0.facet(in: plottedResults, locale: locale) }, locale: locale)
        applySearch()
    }

    // Implementation dependency or cache excluded from Observation-driven view invalidation.
    @ObservationIgnored private var scopedCatalog: [GPURecord] = []

    // Refresh locale-dependent prepared data when the effective locale changes.
    func updateLocale(_ locale: Locale) {
        guard self.locale.identifier != locale.identifier else { return }
        self.locale = Locale(identifier: locale.identifier)
        records = catalog.map { SearchAdapters.gpu($0, locale: locale) }
        refresh()
    }

    // Replace all source collections together so catalog, studies, and measurements cannot become partially
    // updated.
    func replaceDataset(_ data: GPUComparisonDataset) {
        catalog = data.catalog
        studies = data.studies
        measurements = data.measurements
        gpuByID = Dictionary(uniqueKeysWithValues: catalog.map { ($0.id, $0) })
        records = catalog.map { SearchAdapters.gpu($0, locale: locale) }
        updateStudy()
    }

    // Compute rankings search and minimum-filter results separately from the chart's scoped evidence.
    /// Narrows rankings and catalog rows without changing the chart's plotted measurements.
    private func applySearch() {
        let search = SearchQuery(query, locale: locale)
        // Match text once per hardware record, then use its ID to retain every matching
        // measurement. Filtering this already sorted list preserves score order and ties.
        // Match text once per catalog product, then retain every measurement associated with each matching
        // product ID.
        let ids = Set(records.filter { $0.matches(search) }.map { $0.item.id })
        let textMatches = plottedResults.filter { ids.contains($0.gpu.id) }
        textMatchCount = textMatches.count
        filteredResults = textMatches.filter {
            FilterEngine.matches($0, definitions: FilterAdapters.comparison(unit: selectedStudy?.unit ?? "Score"),
                                 criteria: filters.criteria)
        }
        let matching = scopedCatalog.filter { ids.contains($0.id) }
        matchedCount = matching.count
        visibleCatalog = matching.filter { !measuredOnly || measuredGPUIDs.contains($0.id) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        catalogLimit = 50
    }
}
