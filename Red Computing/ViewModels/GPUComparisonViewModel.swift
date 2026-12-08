// Prepares GPU chart scope and ranked results while keeping study units and provenance distinct.

import Foundation
import Observation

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
    var referencePointID: String?
    var referencePoint: GPUComparisonPoint? { plottedResults.first { $0.id == referencePointID } }

    func selectPoint(_ point: GPUComparisonPoint) {
        // Set hardware first because its observer can clear an old measurement ID.
        // Then install the precise result that the user tapped as the reference line.
        selectedGPU = point.gpu.id
        referencePointID = point.id
    }
    /// Cycles tied hits in stable ID order so every coincident measurement remains reachable.
    func selectOverlappingPoints(_ points: [GPUComparisonPoint]) {
        guard !points.isEmpty else { return }
        let ordered = points.sorted { $0.id < $1.id }
        if let index = ordered.firstIndex(where: { $0.id == referencePointID }) {
            selectPoint(ordered[(index + 1) % ordered.count])
        } else {
            selectPoint(ordered[0])
        }
    }

    func selectNearestPoint(_ candidates: [(point: GPUComparisonPoint, distance: Double)]) {
        let valid = candidates.filter { $0.distance.isFinite && $0.distance >= 0 }
        // Distances arrive in screen points from the view's plot coordinates.
        // Ignore taps outside the 32-point hit radius instead of selecting a distant GPU.
        guard let nearest = valid.min(by: { $0.distance < $1.distance }), nearest.distance < 32 else { return }
        // Nearby points are not overlaps. Always honor the closest hit; only
        // cycle when candidates are indistinguishable at the tap location.
        let tied = valid.filter { abs($0.distance - nearest.distance) < 0.001 }
        selectOverlappingPoints(tied.map(\.point))
    }

    var showDesktop = true { didSet { refresh() } }
    var showLaptop = false { didSet { refresh() } }
    var showWorkstation = false { didSet { refresh() } }
    var showAMD = true { didSet { refresh() } }
    var showNVIDIA = true { didSet { refresh() } }
    var showIntel = true { didSet { refresh() } }
    var includeEstimates = true { didSet { refresh() } }
    var manufacturerSummary: String {
        if showAMD && showNVIDIA && showIntel { return "All manufacturers" }
        let names = [(showAMD, "AMD"), (showNVIDIA, "NVIDIA"), (showIntel, "Intel")]
            .filter { $0.0 }.map { $0.1 }
        return names.isEmpty ? "No manufacturers selected" : names.joined(separator: ", ")
    }
    var estimatedCount: Int { plottedResults.filter { $0.measurement.estimated == true }.count }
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
    private(set) var filteredResults: [GPUComparisonPoint] = []
    private(set) var textMatchCount = 0
    var highlightIsHidden: Bool {
        selectedRecord != nil && !filteredResults.contains { $0.gpu.id == selectedGPU }
    }
    @ObservationIgnored private var locale: Locale
    @ObservationIgnored private var records: [SearchRecord<GPURecord>] = []

    var earliestYear = 2008 { didSet { refresh() } }
    var latestYear = 2026 { didSet { refresh() } }
    var measuredOnly = false { didSet { refresh() } }
    var catalogLimit = 50

    private(set) var catalog: [GPURecord]
    private(set) var studies: [GPUStudy]
    private(set) var measurements: [GPUMeasurement]
    let loadError: String?
    @ObservationIgnored private var gpuByID: [String: GPURecord]

    private(set) var visibleCatalog: [GPURecord] = []
    private(set) var highlightOptions: [GPURecord] = []
    private(set) var plottedResults: [GPUComparisonPoint] = []
    private(set) var architectures: [String] = []
    private(set) var chartPositions: [String: Double] = [:]

    func chartPosition(for point: GPUComparisonPoint) -> Double {
        chartPositions[point.id] ?? 0
    }
    private(set) var measuredGPUIDs: Set<String> = []
    private(set) var matchedCount = 0
    private(set) var unmeasuredCount = 0

    convenience init() {
        switch GPUComparisonDataset.bundled {
        case .success(let data):
            self.init(data: data)
        case .failure(let error):
            self.init(data: GPUComparisonDataset(catalog: [], studies: [], measurements: []),
                      loadError: error.localizedDescription)
        }
    }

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

    func includes(_ gpu: GPURecord) -> Bool {
        switch gpu.category {
        case .desktop: showDesktop
        case .laptop: showLaptop
        case .workstation: showWorkstation
        }
    }

    func selectStudy(_ study: GPUStudy) {
        mode = study.mode
        studyID = study.id
    }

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

    /// Rebuilds chart data from study and hardware scope, then derives searchable rankings.
    private func refresh() {
        let matching = catalog.filter { gpu in
            includes(gpu)
                && ((gpu.vendor == "amd" && showAMD) || (gpu.vendor == "nvidia" && showNVIDIA) || (gpu.vendor == "intel" && showIntel))
                // Unknown launch years remain visible only with the full date range.
                && (gpu.year.map { (earliestYear...max(earliestYear, latestYear)).contains($0) }
                    ?? (earliestYear == 2008 && latestYear == 2026))

        }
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
        let releaseYears = Dictionary(grouping: catalog.filter { $0.aggregate != true }, by: \.architecture)
            .mapValues { $0.compactMap(\.year).min() ?? Int.min }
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
                let cluster = points[start..<end].sorted { $0.id < $1.id }
                // Cap neighbor spacing and total horizontal spread within the architecture's
                // column. For a single point, max(1, ...) avoids dividing by zero.
                let step = min(0.16, 0.72 / Double(max(1, cluster.count - 1)))
                for (index, point) in cluster.enumerated() {
                    // Subtract half the index range to center the cluster around its column.
                    // Only X changes here; each point's original performance value remains its Y coordinate.
                    chartPositions[point.id] = Double(column) + (Double(index) - Double(cluster.count - 1) / 2) * step
                }
                start = end
            }
        }
        if !plottedResults.contains(where: { $0.id == referencePointID }) { referencePointID = nil }
        filters.synchronize(FilterAdapters.comparison(unit: selectedStudy?.unit ?? "Score")
            .map { $0.facet(in: plottedResults, locale: locale) }, locale: locale)
        applySearch()
    }

    @ObservationIgnored private var scopedCatalog: [GPURecord] = []

    func updateLocale(_ locale: Locale) {
        guard self.locale.identifier != locale.identifier else { return }
        self.locale = Locale(identifier: locale.identifier)
        records = catalog.map { SearchAdapters.gpu($0, locale: locale) }
        refresh()
    }

    func replaceDataset(_ data: GPUComparisonDataset) {
        catalog = data.catalog
        studies = data.studies
        measurements = data.measurements
        gpuByID = Dictionary(uniqueKeysWithValues: catalog.map { ($0.id, $0) })
        records = catalog.map { SearchAdapters.gpu($0, locale: locale) }
        updateStudy()
    }

    /// Narrows rankings and catalog rows without changing the chart's plotted measurements.
    private func applySearch() {
        let search = SearchQuery(query, locale: locale)
        // Match text once per hardware record, then use its ID to retain every matching
        // measurement. Filtering this already sorted list preserves score order and ties.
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
