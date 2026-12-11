import Foundation
import Testing
@testable import Red_Computing

/// Validates real bundled data, conservative estimate provenance, and comparison state isolation.
@MainActor
struct CPUComparisonTests {
    @Test func typedCPUReferenceKeepsComparisonHistoryAndResolvesExactRecord() async throws {
        let data = try CPUComparisonDataset.load()
        let input = try #require(data.measurements.first { !$0.estimated })
        let destination = GuideDestination.cpuRecord(input.cpuID, studyID: input.studyID, includeEstimates: false)
        let reference = try #require(destination.cpuReference)
        #expect(reference.cpuID == input.cpuID && reference.studyID == input.studyID && !reference.includeEstimates)
        let model = CPURecordDetailViewModel(reference: reference)
        await model.load()
        #expect(model.cpu?.id == input.cpuID && model.result?.id == input.id)
        let navigation = WorkspaceNavigationViewModel()
        navigation.comparisonPath = [destination, .init(id: "cpu-basics")]
        #expect(navigation.openCompare(presentationActive: false))
        #expect(navigation.comparisonPath.isEmpty)
        #expect(GuideDestination(id: "cpu-record/missing").cpuReference == nil)
        let missing = CPURecordDetailViewModel(reference: CPURecordReference(cpuID: "missing", studyID: input.studyID, includeEstimates: true))
        await missing.load()
        #expect(missing.cpu == nil && missing.loadError != nil)
    }

    @Test func catalogLoadsAllCategoriesOnceAndRetainsBrowsingScope() async {
        let model = CPUComparisonViewModel(category: "all")
        await model.loadIfNeeded()
        #expect(model.loadError == nil && !model.isLoading)
        #expect(model.visibleCatalog.count == model.catalog.count)
        model.category = "laptop"
        await model.loadIfNeeded()
        #expect(model.category == "laptop")
        #expect(!model.visibleCatalog.isEmpty && model.visibleCatalog.allSatisfy { $0.category == "laptop" })
        #expect(model.sourceNotice.contains("Wikipedia contributors"))
    }

    @Test func realSQLiteCoverageRecentEntriesAndStudyIsolation() throws {
        let data = try CPUComparisonDataset.load()
        try data.validate()
        #expect(data.catalog.count >= 1700)
        #expect(Set(data.catalog.map(\.vendor)) == ["amd", "intel"])
        #expect(Set(data.catalog.map(\.year)) == Set(2008...2026))
        for name in ["Ryzen 7 9850X3D", "Ryzen 9 9950X3D2 Dual Edition", "Core Ultra 7 270K Plus", "Core Ultra 5 250K Plus"] {
            #expect(data.catalog.contains { $0.name == name && $0.year == 2026 })
        }
        #expect(data.studies.contains { $0.mode == .gaming })
        #expect(data.studies.contains { $0.mode == .compute && $0.kind == "single" })
        #expect(data.studies.contains { $0.mode == .compute && $0.kind == "multi" })
        #expect(data.measurements.contains { $0.estimated })
        #expect(data.measurements.contains { !$0.estimated })
        #expect(data.catalog.count > Set(data.measurements.map(\.cpuID)).count, "No fabricated scores for every catalog entry")
    }

    @Test func estimatesHaveMeasuredBoundingAnchorsInTheirOwnStudy() throws {
        let data = try CPUComparisonDataset.load()
        let byID = Dictionary(uniqueKeysWithValues: data.measurements.map { ($0.id, $0) })
        for estimate in data.measurements where estimate.estimated {
            let low = try #require(estimate.anchorLowID.flatMap { byID[$0] })
            let high = try #require(estimate.anchorHighID.flatMap { byID[$0] })
            let cpu = try #require(data.catalog.first { $0.id == estimate.cpuID })
            let lowCPU = try #require(data.catalog.first { $0.id == low.cpuID })
            let highCPU = try #require(data.catalog.first { $0.id == high.cpuID })
            #expect(cpu.matchesInterpolationConfiguration(of: lowCPU))
            #expect(cpu.matchesInterpolationConfiguration(of: highCPU))
            #expect(!low.estimated && !high.estimated)
            #expect(low.studyID == estimate.studyID && high.studyID == estimate.studyID)
            #expect(low.value <= estimate.value && estimate.value <= high.value)
            #expect(estimate.method.contains("Linear interpolation"))
        }
    }

    @Test func searchMinimumAndHiddenSelectionNeverChangeChart() throws {
        let model = CPUComparisonViewModel(data: try CPUComparisonDataset.load())
        // Exercise a suite with valid interpolation; the current suite has none.
        model.studyID = "legacy-gaming-1"
        #expect(model.estimatedCount > 0)
        let points = model.plottedResults.map(\.id)
        let selected = model.selectedCPU
        model.query = "no-such-processor-xyz"
        #expect(model.rankedResults.isEmpty)
        #expect(model.plottedResults.map(\.id) == points)
        #expect(model.selectedCPU == selected && model.highlightIsHidden)
        model.filters.setMinimum("100000", for: .minimumBenchmark)
        model.resetFilters()
        #expect(model.query == "no-such-processor-xyz")
        #expect(model.selectedCPU == selected)
        model.query = ""
        model.includeEstimates = false
        #expect(model.plottedResults.allSatisfy { !$0.measurement.estimated })
        #expect(model.plottedResults.count < points.count)
    }

    @Test func workloadMinimumsLocaleAndInvalidYearRangeRemainExplicit() throws {
        let model = CPUComparisonViewModel(data: try CPUComparisonDataset.load())
        let gamingID = model.studyID
        model.filters.setMinimum("50", for: .minimumBenchmark)
        model.mode = .compute
        #expect(model.selectedStudy?.mode == .compute)
        #expect(model.filters.criteria[.minimumBenchmark] == nil)
        model.filters.setMinimum("invalid", for: .minimumBenchmark)
        #expect(model.rankedResults.isEmpty && !model.plottedResults.isEmpty)
        model.mode = .gaming
        model.studyID = gamingID
        #expect(model.filters.criteria[.minimumBenchmark] == .minimum(50))
        model.updateLocale(Locale(identifier: "fr_FR"))
        #expect(model.filters.criteria[.minimumBenchmark] == .minimum(50))
        model.earliestYear = 2026
        model.latestYear = 2008
        #expect(model.plottedResults.isEmpty && model.visibleCatalog.isEmpty)
    }

    @Test func corruptionDuplicateIDsAndCrossStudyEstimateFailClosed() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("sqlite")
        defer { try? FileManager.default.removeItem(at: url) }
        try Data("not a SQLite database".utf8).write(to: url)
        #expect(throws: (any Error).self) { try CPUComparisonDataset.load(databaseURL: url) }
        let data = try CPUComparisonDataset.load()
        let first = try #require(data.catalog.first)
        #expect(throws: (any Error).self) {
            try CPUComparisonDataset(catalog: data.catalog + [first], studies: data.studies, measurements: data.measurements).validate()
        }
        let estimate = try #require(data.measurements.first { $0.estimated })
        let low = try #require(data.measurements.first { $0.id == estimate.anchorLowID })
        let high = try #require(data.measurements.first { $0.id == estimate.anchorHighID })
        let otherStudy = try #require(data.studies.first { $0.id != estimate.studyID })
        // Keep the high anchor's CPU and score while changing its study. This isolates
        // cross-study provenance rejection instead of merely testing a missing anchor reference.
        let other = CPUMeasurement(id: "other-study-anchor", cpuID: high.cpuID, studyID: otherStudy.id,
            value: high.value, estimated: false, method: "Test input", anchorLowID: nil, anchorHighID: nil)
        let invalid = CPUMeasurement(id: estimate.id, cpuID: estimate.cpuID, studyID: estimate.studyID,
            value: estimate.value, estimated: true, method: estimate.method, anchorLowID: low.id, anchorHighID: other.id)
        #expect(throws: (any Error).self) {
            try CPUComparisonDataset(catalog: data.catalog, studies: data.studies, measurements: [invalid, low, other]).validate()
        }
    }
}
