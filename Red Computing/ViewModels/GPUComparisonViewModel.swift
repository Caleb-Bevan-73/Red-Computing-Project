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
    var selectedGPU: String = ""
    var referencePointID: String?
    var referencePoint: GPUComparisonPoint? { plottedResults.first { $0.id == referencePointID } }

    func selectPoint(_ point: GPUComparisonPoint) {
        selectedGPU = point.gpu.id
        referencePointID = point.id
    }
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
    var query = "" { didSet { refresh() } }
    var earliestYear = 2008 { didSet { refresh() } }
    var latestYear = 2026 { didSet { refresh() } }
    var measuredOnly = false { didSet { refresh() } }
    var catalogLimit = 50

    let catalog: [GPURecord]
    let studies: [GPUStudy]
    let measurements: [GPUMeasurement]
    let loadError: String?
    private let gpuByID: [String: GPURecord]

    private(set) var visibleCatalog: [GPURecord] = []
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

    init(data: GPUComparisonDataset, loadError: String? = nil) {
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

    func resetFilters() {
        showDesktop = true
        showLaptop = false
        showWorkstation = false
        showAMD = true
        showNVIDIA = true
        showIntel = true
        includeEstimates = true
        query = ""
        earliestYear = 2008
        latestYear = 2026
        measuredOnly = false
    }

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

    private func refresh() {
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matching = catalog.filter { gpu in
            includes(gpu)
                && ((gpu.vendor == "amd" && showAMD) || (gpu.vendor == "nvidia" && showNVIDIA) || (gpu.vendor == "intel" && showIntel))
                // Unknown launch years remain visible only with the full date range.
                && (gpu.year.map { (earliestYear...max(earliestYear, latestYear)).contains($0) }
                    ?? (earliestYear == 2008 && latestYear == 2026))
                && (search.isEmpty || "\(gpu.name) \(gpu.architecture) \(gpu.detail)"
                    .localizedStandardContains(search))
        }
        let matchingIDs = Set(matching.map(\.id))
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
        measuredGPUIDs = Set(plottedResults.filter { $0.measurement.estimated != true }.map { $0.gpu.id })
        matchedCount = matching.count
        unmeasuredCount = matching.count - measuredGPUIDs.count
        visibleCatalog = matching.filter { !measuredOnly || measuredGPUIDs.contains($0.id) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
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
            var start = 0
            while start < points.count {
                var end = start + 1
                // Spread identical and visually close scores without changing the Y axis.
                while end < points.count,
                      points[start].measurement.value - points[end].measurement.value < chartMaximum * 0.025 {
                    end += 1
                }
                let cluster = points[start..<end].sorted { $0.id < $1.id }
                let step = min(0.16, 0.72 / Double(max(1, cluster.count - 1)))
                for (index, point) in cluster.enumerated() {
                    chartPositions[point.id] = Double(column) + (Double(index) - Double(cluster.count - 1) / 2) * step
                }
                start = end
            }
        }
        if !visibleCatalog.contains(where: { $0.id == selectedGPU }) {
            selectedGPU = plottedResults.first?.gpu.id ?? visibleCatalog.first?.id ?? ""
        }
        if !plottedResults.contains(where: { $0.id == referencePointID }) { referencePointID = nil }
        catalogLimit = 50
    }
}
