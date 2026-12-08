// Checks GPU data contracts, chart selection, study scope, and search/filter behavior.

import Foundation
import Testing
@testable import Red_Computing

@MainActor
struct GPUComparisonTests {
    private func fixture() -> GPUComparisonDataset {
        func gpu(_ id: String, _ category: GPUCategory, mobile: Bool = false) -> GPURecord {
            GPURecord(id: id, name: id, vendor: "nvidia", architecture: "Fixture",
                      category: category, mobile: mobile, year: 2022, memoryGB: 8,
                      memoryType: nil, powerW: nil, sourceURL: "https://example.com")
        }
        let studies = [
            GPUStudy(id: "raster", mode: .raster, title: "Raster", unit: "FPS",
                     sourceURL: "https://example.com", notes: "", resolutions: ["1440p", "4K"],
                     configurations: ["Standard"], published: "2022"),
            GPUStudy(id: "blender", mode: .blender, title: "Blender", unit: "Score",
                     sourceURL: "https://example.com", notes: "", resolutions: [],
                     configurations: ["Standard"], published: "2022")
        ]
        func score(_ id: String, _ gpuID: String, _ value: Double, _ resolution: String, study: String = "raster") -> GPUMeasurement {
            GPUMeasurement(id: id, gpuID: gpuID, studyID: study, value: value,
                           resolution: resolution, configuration: "Standard", context: "", low: nil, sourceURL: nil)
        }
        return GPUComparisonDataset(
            catalog: [gpu("A", .desktop), gpu("B", .desktop), gpu("Laptop", .laptop, mobile: true),
                      gpu("Pro", .workstation), gpu("Mobile Pro", .workstation, mobile: true),
                      gpu("Unmeasured", .desktop)],
            studies: studies,
            measurements: [score("a1440", "A", 40, "1440p"), score("b1440", "B", 40, "1440p"),
                           score("a4k", "A", 20, "4K"), score("b4k", "B", 30, "4K"),
                           score("blender", "Pro", 500, "", study: "blender")]
        )
    }

    @Test func rankingsFollowResolutionAndNeverUseMissingAsZero() {
        let model = GPUComparisonViewModel(data: fixture())
        #expect(model.plottedResults.map { $0.gpu.id } == ["A", "B"])
        model.resolution = "4K"
        #expect(model.plottedResults.map { $0.gpu.id } == ["B", "A"])
        #expect(model.unmeasuredCount == 1)
        #expect(model.visibleCatalog.contains { $0.id == "Unmeasured" })
        #expect(!model.plottedResults.contains { $0.gpu.id == "Unmeasured" })
        model.measuredOnly = true
        #expect(Set(model.visibleCatalog.map(\.id)) == ["A", "B"])
    }

    @Test func allCategoryCombinationsHaveExplicitSemantics() {
        let model = GPUComparisonViewModel(data: fixture())
        for desktop in [false, true] {
            for laptop in [false, true] {
                for workstation in [false, true] {
                    model.showDesktop = desktop
                    model.showLaptop = laptop
                    model.showWorkstation = workstation
                    let ids = Set(model.visibleCatalog.map(\.id))
                    #expect(ids.contains("A") == desktop)
                    #expect(ids.contains("Laptop") == laptop)
                    #expect(ids.contains("Pro") == workstation)
                    #expect(ids.contains("Mobile Pro") == workstation)
                    #expect(model.noCategoriesSelected == (!desktop && !laptop && !workstation))
                    if model.noCategoriesSelected {
                        #expect(model.plottedResults.isEmpty)
                        #expect(model.selectedGPU == "A")
                    }
                }
            }
        }
    }

    @Test func workloadChangeKeepsUnitsAndTestSuitesSeparate() {
        let model = GPUComparisonViewModel(data: fixture())
        model.showWorkstation = true
        model.mode = .blender
        #expect(model.studyID == "blender")
        #expect(model.resolution.isEmpty)
        #expect(model.plottedResults.count == 1)
        #expect(model.plottedResults.first?.gpu.id == "Pro")
        #expect(model.selectedStudy?.unit == "Score")
        model.mode = .raster
        #expect(model.resolution == "1440p")
        #expect(model.plottedResults.allSatisfy { $0.measurement.studyID == "raster" })
    }

    @Test func searchResetAndHiddenSelectionStayConsistent() {
        let model = GPUComparisonViewModel(data: fixture())
        model.selectedGPU = "A"
        model.showLaptop = true
        model.query = "Laptop"
        #expect(model.visibleCatalog.map(\.id) == ["Laptop"])
        #expect(model.selectedGPU == "A" && model.highlightIsHidden)
        #expect(model.plottedResults.count == 2 && model.filteredResults.isEmpty)
        model.query = "nothing matches"
        #expect(model.visibleCatalog.isEmpty && model.selectedGPU == "A")
        model.resetFilters()
        #expect(model.query == "nothing matches" && model.visibleCatalog.isEmpty)
        model.query = ""
        #expect(model.visibleCatalog.count == 3)
        model.latestYear = 2008
        #expect(model.visibleCatalog.isEmpty && model.selectedGPU == "A")
    }

    @Test func minimumValuesRemainSpecificToTheirStudyAndUnit() {
        let model = GPUComparisonViewModel(data: fixture())
        model.filters.setMinimum("35", for: .minimumBenchmark)
        #expect(model.filteredResults.count == 2)
        model.showWorkstation = true
        model.mode = .blender
        #expect(model.filters.activeCount == 0 && model.filteredResults.first?.measurement.value == 500)
        model.filters.setMinimum("600", for: .minimumBenchmark)
        #expect(model.filteredResults.isEmpty && model.plottedResults.count == 1)
        model.mode = .raster
        #expect(model.filters.criteria[.minimumBenchmark] == .minimum(35))
        #expect(model.filteredResults.count == 2)
    }

    @Test func bundledCatalogLoadsAndPreservesVariants() throws {
        let data = try GPUComparisonDataset.load()
        try data.validate()
        #expect(data.catalog.count > 1500)
        #expect(data.measurements.count > 600)
        #expect(Set(data.studies.map(\.mode)) == Set(GPUWorkload.allCases))
        #expect(data.catalog.contains { $0.year == 2008 && $0.vendor == "amd" })
        #expect(data.catalog.contains { $0.year == 2008 && $0.vendor == "nvidia" })
        #expect(data.catalog.contains { $0.name == "Arc A350M" && $0.category == .laptop })
        #expect(!data.catalog.contains { $0.vendor == "intel" && !$0.name.contains("Arc ") })
        let desktop = try #require(data.catalog.first { $0.name == "GeForce RTX 4090" })
        let laptop = try #require(data.catalog.first { $0.name == "GeForce RTX 4090 Mobile" })
        #expect(desktop.id != laptop.id)
        #expect(desktop.memoryGB == 24 && laptop.memoryGB == 16)
        let arc8 = try #require(data.catalog.first { $0.name == "Arc A770 8 GB" })
        let arc16 = try #require(data.catalog.first { $0.name == "Arc A770" })
        #expect(arc8.id != arc16.id && arc8.memoryGB == 8 && arc16.memoryGB == 16)
        #expect(!data.measurements.contains { $0.gpuID == laptop.id && $0.studyID == "raster-current" && $0.estimated != true })
        let amd4 = try #require(data.catalog.first { $0.name == "Radeon RX 5500 XT" })
        let amd8 = try #require(data.catalog.first { $0.name == "Radeon RX 5500 XT 8 GB" })
        #expect(amd4.memoryGB == 4 && amd8.memoryGB == 8)
    }

    @Test func enhancedResultsAreMeasuredIndependently() throws {
        let data = try GPUComparisonDataset.load()
        let model = GPUComparisonViewModel(data: data)
        model.mode = .enhanced
        #expect(model.configuration == "FSR 3 Quality + FG")
        let id = try #require(data.catalog.first { $0.name == "GeForce RTX 4090" }?.id)
        #expect(model.plottedResults.first { $0.gpu.id == id }?.measurement.value == 214.2)
        model.configuration = "Native"
        #expect(model.plottedResults.first { $0.gpu.id == id }?.measurement.value == 104.9)
        #expect(Set(model.plottedResults.map { $0.gpu.vendor }) == ["amd", "nvidia", "intel"])
    }

    @Test func untestedMultiFrameGenerationCombinationsStayMissing() throws {
        let model = GPUComparisonViewModel(data: try GPUComparisonDataset.load())
        model.mode = .enhanced
        model.studyID = "cyberpunk-dlss4"
        model.configuration = "DLSS Quality + MFG 4×"
        #expect(model.plottedResults.count == 2)
        #expect(Set(model.plottedResults.map { $0.measurement.value }) == [194.9, 122.2])
        #expect(model.plottedResults.allSatisfy { $0.gpu.name.contains("RTX 50") })
        model.configuration = "DLSS Quality"
        #expect(model.plottedResults.count == 4)
    }

    @Test func workstationSystemsAreNotCollapsedIntoOneGPUScore() throws {
        let data = try GPUComparisonDataset.load()
        let model = GPUComparisonViewModel(data: data)
        model.showLaptop = true
        model.showWorkstation = true
        model.mode = .cad
        let mobile = model.plottedResults.filter { $0.gpu.name == "RTX 5000 Mobile Ada Generation" }
        #expect(mobile.count == 2)
        #expect(Set(mobile.map { $0.measurement.context }).count == 2)
        #expect(Set(mobile.map { $0.measurement.value }).count == 2)
        model.showLaptop = false
        #expect(model.plottedResults.contains { $0.gpu.mobile && $0.gpu.category == .workstation })
    }

    @Test func syntheticModelFamiliesDoNotAcquireSpecificVariantScores() throws {
        let data = try GPUComparisonDataset.load()
        let model = GPUComparisonViewModel(data: data)
        model.showLaptop = true
        model.showWorkstation = true
        model.studyID = "timespy-aggregate"
        #expect(model.plottedResults.count > 200)
        #expect(model.plottedResults.allSatisfy { $0.gpu.aggregate == true && $0.gpu.memoryGB == nil })
        #expect(model.plottedResults.contains { $0.gpu.category == .laptop })
        #expect(model.plottedResults.contains { $0.gpu.category == .workstation })
        #expect(model.plottedResults.contains { $0.gpu.vendor == "intel" })
        let concrete = try #require(data.catalog.first { $0.name == "GeForce RTX 4090 Mobile" })
        #expect(!model.plottedResults.contains { $0.gpu.id == concrete.id })
    }

    @Test func desktopDefaultsAndReferenceSelectionAreStable() throws {
        let model = GPUComparisonViewModel(data: fixture())
        #expect(model.showDesktop && !model.showLaptop && !model.showWorkstation)
        let point = try #require(model.plottedResults.first)
        model.selectPoint(point)
        #expect(model.referencePoint?.id == point.id)
        #expect(model.referencePoint?.measurement.value == 40)
        model.resolution = "4K"
        #expect(model.referencePoint == nil)
        model.showLaptop = true
        model.resetFilters()
        #expect(!model.showLaptop && !model.showWorkstation)
    }

    @Test func verifiedRadeonScoresPreserveSourceRanking() throws {
        let data = try GPUComparisonDataset.load()
        let model = GPUComparisonViewModel(data: data)
        #expect(model.studyID == "raster-average")
        model.studyID = "raster-2022"
        #expect(!data.studies.contains { $0.id == "raster-2026" })
        let faster = try #require(model.plottedResults.first { $0.gpu.name == "Radeon RX 6650 XT" })
        let slower = try #require(model.plottedResults.first { $0.gpu.name == "Radeon RX 6600 XT" })
        #expect(faster.measurement.value == 54.5)
        #expect(slower.measurement.value == 52.2)
        #expect(faster.measurement.value > slower.measurement.value)
        model.studyID = "raster-current"
        #expect(model.plottedResults.first { $0.gpu.name == "Radeon RX 6650 XT" }?.measurement.value == 38.0)
        #expect(model.plottedResults.first { $0.gpu.name == "Radeon RX 6600 XT" }?.measurement.value == 40.7)
    }

    @Test func manufacturerCheckboxesSupportMultipleAndEmptySelections() throws {
        let model = GPUComparisonViewModel(data: try GPUComparisonDataset.load())
        model.showNVIDIA = false
        #expect(model.visibleCatalog.allSatisfy { $0.vendor != "nvidia" })
        #expect(model.visibleCatalog.contains { $0.vendor == "amd" })
        #expect(model.visibleCatalog.contains { $0.vendor == "intel" })
        model.showAMD = false
        model.showIntel = false
        #expect(model.plottedResults.isEmpty && model.visibleCatalog.isEmpty)
        model.resetFilters()
        #expect(model.showAMD && model.showNVIDIA && model.showIntel)
    }

    @Test func estimatesAreExplicitOptionalAndNeverReplaceMeasurements() throws {
        let data = try GPUComparisonDataset.load()
        let model = GPUComparisonViewModel(data: data)
        model.showLaptop = true
        model.showWorkstation = true
        #expect(model.plottedResults.contains { $0.gpu.category == .laptop && $0.measurement.estimated == true })
        #expect(model.plottedResults.contains { $0.gpu.category == .workstation && $0.measurement.estimated == true })
        let estimated = try #require(model.plottedResults.first { $0.measurement.estimated == true })
        model.selectPoint(estimated)
        model.includeEstimates = false
        #expect(model.referencePoint == nil)
        #expect(model.estimatedCount == 0)
        #expect(model.plottedResults.allSatisfy { $0.measurement.estimated != true })
        let records = Dictionary(uniqueKeysWithValues: data.catalog.map { ($0.id, $0) })
        let measuredKeys = Set(data.measurements.filter { $0.estimated != true }.map {
            "\($0.gpuID)|\($0.studyID)|\($0.resolution)|\($0.configuration)"
        })
        for value in data.measurements where value.estimated == true {
            #expect((records[value.gpuID]?.year ?? 0) >= 2014)
            #expect(["raster-2022", "raster-current", "raster-average"].contains(value.studyID))
            #expect(value.estimateMethod?.isEmpty == false)
            #expect(value.low == nil)
            #expect(!measuredKeys.contains("\(value.gpuID)|\(value.studyID)|\(value.resolution)|\(value.configuration)"))
        }
    }

    @Test func currentDefaultIncludesBlackwellAndStartsWithoutCallout() throws {
        let model = GPUComparisonViewModel(data: try GPUComparisonDataset.load())
        #expect(model.referencePointID == nil)
        #expect(model.architectures.contains { $0.contains("Blackwell") })
        model.mode = .enhanced
        model.mode = .raster
        #expect(model.studyID == "raster-average")
    }

    @Test func everyOverlappingPointCanBeSelected() throws {
        let model = GPUComparisonViewModel(data: fixture())
        let points = model.plottedResults
        #expect(points.count == 2)
        model.selectOverlappingPoints(points)
        let first = try #require(model.referencePointID)
        model.selectOverlappingPoints(points)
        #expect(model.referencePointID != first)
        model.selectOverlappingPoints(points)
        #expect(model.referencePointID == first)
        model.referencePointID = nil
        #expect(model.referencePoint == nil)
    }

    @Test func tappingNearbyPointsAlwaysSelectsTheClosestPoint() throws {
        let model = GPUComparisonViewModel(data: fixture())
        let a = try #require(model.plottedResults.first)
        let b = try #require(model.plottedResults.last)
        model.selectPoint(a)
        model.selectNearestPoint([(a, 0), (b, 2)])
        #expect(model.referencePointID == a.id)
        model.selectNearestPoint([(a, 2), (b, 0)])
        #expect(model.referencePointID == b.id)
        model.selectNearestPoint([(b, 2), (a, 0)])
        #expect(model.referencePointID == a.id)
        model.selectNearestPoint([(a, 0), (b, 0)])
        #expect(model.referencePointID == b.id)
        model.selectNearestPoint([(a, 40), (b, .nan)])
        #expect(model.referencePointID == b.id)
    }

    @Test func overlapping5090VariantsHaveSeparateSelectablePositions() throws {
        let model = GPUComparisonViewModel(data: try GPUComparisonDataset.load())
        let names = Set(["GeForce RTX 5090", "GeForce RTX 5090 D", "GeForce RTX 5090 D V2"])
        let points = model.plottedResults.filter { names.contains($0.gpu.name) }
        #expect(points.count == 3)
        #expect(Set(points.map { model.chartPosition(for: $0) }).count == 3)
        #expect(Set(points.map { $0.measurement.value }).count == 1)
        let column = try #require(model.architectures.firstIndex(of: "Blackwell 2.0"))
        #expect(points.allSatisfy { abs(model.chartPosition(for: $0) - Double(column)) < 0.5 })
        for point in points {
            let hits = points.map { other in
                (point: other, distance: abs(model.chartPosition(for: other) - model.chartPosition(for: point)) * 110)
            }
            model.selectNearestPoint(hits)
            #expect(model.referencePointID == point.id)
        }
    }

    @Test func currentChartRetainsOlderGenerations() throws {
        let model = GPUComparisonViewModel(data: try GPUComparisonDataset.load())
        #expect(model.architectures.contains("Maxwell 2.0"))
        #expect(model.architectures.contains("Pascal"))
        #expect(model.architectures.contains("GCN 2.0"))
        #expect(model.plottedResults.contains { $0.gpu.year == 2014 })
        #expect(model.plottedResults.contains { $0.gpu.name == "Arc A770" })
        #expect(model.plottedResults.filter { $0.gpu.vendor == "intel" }.allSatisfy { ($0.gpu.year ?? 0) >= 2022 })
    }

    @Test func rasterAverageUsesMeasuredArcResultsAndCoversDesktopFamilies() throws {
        let model = GPUComparisonViewModel(data: try GPUComparisonDataset.load())
        for resolution in ["1080p", "1440p", "4K"] {
            model.resolution = resolution
            let a = try #require(model.plottedResults.first { $0.gpu.name == "Arc A770" })
            let b = try #require(model.plottedResults.first { $0.gpu.name == "Arc B580" })
            #expect(a.measurement.value < b.measurement.value)
            #expect(a.measurement.estimated != true && b.measurement.estimated != true)
            let baseline = try #require(model.plottedResults.first { $0.gpu.name == "GeForce RTX 4060" })
            #expect(baseline.measurement.value == 100)
            let plotted = Set(model.plottedResults.map { $0.gpu.id })
            let families = ["GeForce RTX 50", "GeForce RTX 40", "GeForce RTX 30", "GeForce RTX 20", "GeForce GTX 10"]
            for prefix in families {
                let family = model.catalog.filter { $0.category == .desktop && $0.name.hasPrefix(prefix) }
                #expect(!family.isEmpty)
                #expect(family.allSatisfy { plotted.contains($0.id) })
            }
        }
        model.resolution = "1440p"
        #expect(model.plottedResults.first { $0.gpu.name == "Arc A770" }?.measurement.value == 94.9)
        #expect(model.plottedResults.first { $0.gpu.name == "Arc B580" }?.measurement.value == 107.59)
        model.mode = .ai
        let represented = Set(model.plottedResults.map { $0.gpu.id }).union(model.unratedGPUs.map(\.id))
        #expect(represented == Set(model.visibleCatalog.map(\.id)))
    }

    @Test func laptopAndWorkstationTogglesExposeHistoricalPointsWithoutChangingScores() throws {
        let model = GPUComparisonViewModel(data: try GPUComparisonDataset.load())
        let desktop = try #require(model.plottedResults.first { $0.gpu.name == "GeForce RTX 4090" })
        model.showLaptop = true
        let laptop = try #require(model.plottedResults.first { $0.gpu.name == "GeForce RTX 4090 Mobile" })
        #expect(laptop.measurement.value < desktop.measurement.value)
        #expect(model.plottedResults.contains { $0.gpu.category == .laptop && $0.gpu.year == 2014 })
        let oldLaptop = try #require(model.plottedResults.first { $0.gpu.name == "GeForce GTX 950M" })
        #expect(oldLaptop.measurement.estimated == true)
        #expect(oldLaptop.measurement.estimateMethod?.contains("No laptop/workstation multiplier") == true)
        #expect(model.plottedResults.first { $0.id == desktop.id }?.measurement.value == desktop.measurement.value)
        model.showDesktop = false
        model.showLaptop = false
        model.showWorkstation = true
        #expect(model.plottedResults.allSatisfy { $0.gpu.category == .workstation })
        #expect(model.plottedResults.contains { $0.gpu.mobile })
        #expect(model.plottedResults.contains { $0.gpu.year == 2014 })
        #expect(model.plottedResults.contains { $0.gpu.name == "FirePro W2100" })
        #expect(model.plottedResults.contains { $0.gpu.name == "Quadro M1000M" })
        model.mode = .cad
        #expect(!model.plottedResults.isEmpty)
        #expect(model.plottedResults.allSatisfy { $0.measurement.estimated != true })
    }

    @Test func invalidSQLiteIsRejected() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data("not a SQLite database".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(throws: (any Error).self) { try GPUComparisonDataset.load(databaseURL: url) }
    }

    @Test func invalidReferencesAndNonfiniteMeasurementsAreRejected() {
        let data = fixture()
        let invalid = GPUMeasurement(id: "bad", gpuID: "unknown", studyID: "raster", value: .nan,
                                     resolution: "1440p", configuration: "Standard", context: "", low: nil, sourceURL: nil)
        let broken = GPUComparisonDataset(catalog: data.catalog, studies: data.studies, measurements: [invalid])
        #expect(throws: GPUComparisonDataset.DataError.self) { try broken.validate() }
        let empty = GPUComparisonViewModel(data: GPUComparisonDataset(catalog: [], studies: [], measurements: []))
        #expect(empty.plottedResults.isEmpty && empty.selectedGPU.isEmpty)
    }
}
