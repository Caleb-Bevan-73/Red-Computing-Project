// Checks typed filter matching, numeric input, unavailable values, and filter state synchronization.
// Reading these checks: FilterTests keeps its fixtures and expected outcomes together.
// Each case sets up its own scenario, performs the operation, then asserts the promised behavior.

import Foundation
import Testing
@testable import Red_Computing

@MainActor
struct FilterTests {
    private let english = Locale(identifier: "en_US")

    // A new screen/category and facet need only typed extractors. No production
    // category enum, matcher, summary, reset or control code knows this fixture.
    private struct StorageFixture {
        // Identifies this value within its owning collection or stored snapshot.
        let id: Int
        let connection: String?
        let capacity: Double?
        let removable: Bool
    }

    private var futureStorage: [FilterDefinition<StorageFixture>] {
        [
            FilterDefinition(id: FilterID(rawValue: "connection"), title: "Connection", attribute: .choices(unit: nil) {
                $0.connection.map(FilterChoiceValue.text)
            }),
            FilterDefinition(id: FilterID(rawValue: "capacity"), title: "Capacity", attribute: .minimum(unit: .gigabytes, value: { $0.capacity })),
            FilterDefinition(id: FilterID(rawValue: "removable"), title: "Removable", attribute: .flag(value: { $0.removable }))
        ]
    }

    // Verify the scenario: pure Predicates ORAND Inclusive And Unknown.
    @Test func purePredicatesORANDInclusiveAndUnknown() {
        let fixtures = [
            StorageFixture(id: 1, connection: "USB", capacity: 10, removable: true),
            StorageFixture(id: 2, connection: "SATA", capacity: 20, removable: false),
            StorageFixture(id: 3, connection: nil, capacity: nil, removable: true)
        ]
        let connection = FilterID(rawValue: "connection"), capacity = FilterID(rawValue: "capacity"), removable = FilterID(rawValue: "removable")
        func matches(_ criteria: [FilterID: FilterCriterion]) -> [Int] {
            fixtures.filter { FilterEngine.matches($0, definitions: futureStorage, criteria: criteria) }.map(\.id)
        }
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(matches([:]) == [1, 2, 3])
        #expect(matches([connection: .choices([])]) == [1, 2, 3])
        #expect(matches([connection: .choices([.text("USB"), .text("SATA")])]) == [1, 2])
        #expect(matches([connection: .choices([.text("USB"), .text("SATA")]), capacity: .minimum(20)]) == [2])
        #expect(matches([capacity: .minimum(0)]) == [1, 2])
        #expect(matches([capacity: .minimum(20), removable: .flag]).isEmpty)
        #expect(matches([capacity: .invalidMinimum]).isEmpty)
        #expect(matches([FilterID(rawValue: "removed"): .flag]).isEmpty)
        #expect(matches([FilterID(rawValue: "removed"): .choices([])]) == [1, 2, 3])
        let expanded = fixtures + [StorageFixture(id: 4, connection: "Future connection", capacity: 30, removable: true)]
        let facet = futureStorage[0].facet(in: expanded, locale: english)
        #expect(facet.choices.map(\.value).contains(.text("Future connection")))
        #expect(FilterEngine.matches(expanded[3], definitions: futureStorage, criteria: [connection: .choices([.text("Future connection")])]))
    }

    // Verify the scenario: minimum Parsing Locale And Invalid Input.
    @Test func minimumParsingLocaleAndInvalidInput() {
        let measured = FilterDefinition<Double>(id: .minimumBenchmark, title: "Minimum", attribute: .minimum(unit: .framesPerSecond, value: { $0 }))
        // Record whether the required condition holds; a failed expectation identifies the regression.
        #expect(!measured.matches(.nan, criterion: .minimum(0)))
        #expect(!measured.matches(.infinity, criterion: .minimum(0)))
        #expect(FilterEngine.minimum(" \n ", locale: english) == nil)
        #expect(FilterChoiceValue.specified(" \n ") == nil)
        #expect(FilterEngine.minimum("0", locale: english) == .minimum(0))
        #expect(FilterEngine.minimum("850.25", locale: english) == .minimum(850.25))
        #expect(FilterEngine.minimum("850,25", locale: Locale(identifier: "fr_FR")) == .minimum(850.25))
        #expect(FilterEngine.minimum("١٥٠٫٥", locale: Locale(identifier: "ar_SA")) == .minimum(150.5))
        #expect(FilterEngine.minimum("１５０.５", locale: Locale(identifier: "ja_JP")) == .minimum(150.5))
        #expect(FilterEngine.minimum("Ⅷ", locale: english) == .invalidMinimum)
        for input in ["-1", "nan", "inf", "1e999", "750 W", "1,000", "1..2", "."] {
            #expect(FilterEngine.minimum(input, locale: english) == .invalidMinimum)
        }
    }

    // Verify the scenario: units And Real Descriptors Are Explicit.
    @Test func unitsAndRealDescriptorsAreExplicit() {
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(FilterUnit.storageGigabytes.label(1_000, locale: english) == "1 TB")
        #expect(FilterUnit.storageGigabytes.label(2_000, locale: english) == "2 TB")
        #expect(FilterUnit.storageGigabytes.label(1_024, locale: english) == "1024 GB")
        #expect(FilterUnit.gigabytes.label(64, locale: english) == "64 GB")
        #expect(FilterUnit.megatransfersPerSecond.label(4_800, locale: english) == "4800 MT/s")
        #expect(FilterUnit.watts.label(750, locale: english) == "750 W")
        #expect(FilterUnit.framesPerSecond.label(0.1, locale: english) == "0.1 FPS")
        #expect(FilterAdapters.components(.gpu).map(\.id) == [.hideKnownIncompatible])
        #expect(FilterAdapters.components(.cpu).map(\.id) == [.socket, .memoryGeneration, .hideKnownIncompatible])
        #expect(FilterAdapters.components(.motherboard).map(\.id) == [.socket, .chipset, .memoryGeneration, .hideKnownIncompatible])
        #expect(FilterAdapters.components(.storage).map(\.id) == [.capacity, .storageInterface, .formFactor, .hideKnownIncompatible])
    }

    // Verify the scenario: new Catalog Values Flow Through Existing Adapter And Locale Retains Precision.
    @Test func newCatalogValuesFlowThroughExistingAdapterAndLocaleRetainsPrecision() async {
        let future = Part(id: "fixture-storage", name: "Fixture storage", kind: .storage, detail: "", technology: "", resource: "",
                          specifications: .storage(StorageSpecifications(interface: "Future interface", formFactor: "Future form", capacityGB: 4_000)))
        // Exercise the workspace owner with this fixture’s dependencies instead of editing real user work.
        let owner = MyBuildsViewModel(store: MemoryBuildStore(), catalog: ComponentCatalog.legacyParts + [future])
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await owner.waitForIdle()
        let storage = ComponentSearchViewModel(kind: .storage, workspace: owner, locale: english)
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(storage.filters.facets.first { $0.id == .capacity }?.choices.contains { $0.value == .integer(4_000) && $0.title == "4 TB" } == true)
        storage.filters.setChoice(.text("Future interface"), for: .storageInterface, selected: true)
        storage.filters.setChoice(.text("Future form"), for: .formFactor, selected: true)
        storage.filters.setChoice(.integer(4_000), for: .capacity, selected: true)
        #expect(storage.results.map(\.id) == [future.id])
        let definition = FilterDefinition<Double>(id: .minimumBenchmark, title: "Minimum", attribute: .minimum(unit: .framesPerSecond, value: { $0 }))
        let filters = FilterViewModel()
        filters.synchronize([definition.facet(in: [10], locale: english)], locale: english)
        filters.setMinimum("1.23456", for: .minimumBenchmark)
        filters.synchronize([definition.facet(in: [10], locale: Locale(identifier: "fr_FR"))], locale: Locale(identifier: "fr_FR"))
        #expect(filters.criteria[.minimumBenchmark] == .minimum(1.23456))
        #expect(FilterEngine.minimum(filters.minimumInputs[.minimumBenchmark] ?? "", locale: Locale(identifier: "fr_FR")) == .minimum(1.23456))
        let arabic = Locale(identifier: "ar_SA")
        filters.synchronize([definition.facet(in: [10], locale: arabic)], locale: arabic)
        #expect(FilterEngine.minimum(filters.minimumInputs[.minimumBenchmark] ?? "", locale: arabic) == .minimum(1.23456))
    }

    // Verify the scenario: unavailable Choice Retained With Units Until Explicit Reset.
    @Test func unavailableChoiceRetainedWithUnitsUntilExplicitReset() {
        let definition = FilterDefinition<Int>(id: .capacity, title: "Total kit capacity",
            attribute: .choices(unit: .gigabytes, value: { .integer($0) }))
        let filters = FilterViewModel()
        filters.synchronize([definition.facet(in: [32, 64], locale: english)], locale: english)
        filters.setChoice(.integer(64), for: .capacity, selected: true)
        filters.synchronize([definition.facet(in: [32, 128], locale: english)], locale: english)
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(filters.activeCount == 1 && filters.isSelected(.integer(64), for: .capacity))
        #expect(filters.summaries[0].detail.contains("64 GB (unavailable)"))
        #expect(filters.facets[0].choices.map(\.value) == [.integer(32), .integer(128)])
        #expect(filters.choices(for: filters.facets[0]).last?.title == "64 GB (unavailable)")
        filters.setChoice(.integer(128), for: .capacity, selected: true)
        #expect(filters.summaries[0].detail.hasPrefix("64 GB"))
        #expect(FilterEngine.matches(128, definitions: [definition], criteria: filters.criteria))
        #expect(!FilterEngine.matches(32, definitions: [definition], criteria: filters.criteria))
        filters.synchronize([], locale: english)
        #expect(filters.summaries[0].detail.contains("Filter unavailable"))
        filters.remove(.capacity)
        #expect(filters.activeCount == 0 && filters.summaries.isEmpty)
        filters.setMinimum("1", for: .minimumWatts)
        filters.reset()
        #expect(filters.criteria.isEmpty && filters.minimumInputs.isEmpty)
    }

    // Verify the scenario: component Choices Combine With Search And Preserve Selection And Category
    // Isolation.
    @Test func componentChoicesCombineWithSearchAndPreserveSelectionAndCategoryIsolation() async {
        let store = MemoryBuildStore()
        // Exercise the workspace owner with this fixture’s dependencies instead of editing real user work.
        let owner = MyBuildsViewModel(store: store, catalog: ComponentCatalog.legacyParts)
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await owner.waitForIdle()
        owner.select("KF548C38BBK2-32", for: .ram)
        await owner.waitForIdle()
        let writes = store.savedWorkspaces.count
        let ram = ComponentSearchViewModel(kind: .ram, workspace: owner, locale: english)
        let board = ComponentSearchViewModel(kind: .motherboard, workspace: owner, locale: english)
        let originalIDs = ram.results.map(\.id)
        ram.filters.setChoice(.integer(64), for: .capacity, selected: true)
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(ram.results.map(\.id) == ["KF548C38BBK2-64"])
        #expect(ram.hiddenSelection != nil && owner.configuration.ramID == "KF548C38BBK2-32")
        #expect(ram.filters.facets.first { $0.id == .capacity }?.choices.count == 2)
        ram.filters.setChoice(.integer(32), for: .capacity, selected: true)
        #expect(ram.results.map(\.id) == originalIDs && ram.filters.activeCount == 1)
        ram.filters.setChoice(.text("DDR5"), for: .memoryGeneration, selected: true)
        ram.filters.setChoice(.integer(4_800), for: .memorySpeed, selected: true)
        ram.query = "64"
        #expect(ram.textMatchCount == 1 && ram.results.count == 1 && ram.filters.activeCount == 3)
        ram.query = ""
        #expect(ram.results.map(\.id) == originalIDs && ram.filters.activeCount == 3)
        ram.query = "64"
        ram.filters.reset()
        #expect(ram.query == "64" && ram.results.count == 1)
        #expect(board.filters.activeCount == 0 && board.results.count == 2)
        #expect(store.savedWorkspaces.count == writes)
    }

    // Verify the scenario: build Refresh Uses Cached Checks And Selection Still Validates.
    @Test func buildRefreshUsesCachedChecksAndSelectionStillValidates() async {
        let store = MemoryBuildStore()
        // Exercise the workspace owner with this fixture’s dependencies instead of editing real user work.
        let owner = MyBuildsViewModel(store: store, catalog: ComponentCatalog.legacyParts)
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await owner.waitForIdle()
        owner.cpuID = "7600"
        await owner.waitForIdle()
        var checks = 0
        let board = ComponentSearchViewModel(kind: .motherboard, workspace: owner, locale: english) {
            checks += 1
            return BuildCompatibility.checks(for: $0, in: $1, catalog: $2)
        }
        board.hideKnownIncompatible = true
        board.filters.setChoice(.text("LGA1700"), for: .socket, selected: true)
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(board.results.isEmpty && checks == 2)
        board.query = "Z790"
        board.filters.reset()
        #expect(checks == 2 && board.results.count == 1 && !board.results[0].canSelect)
        board.hideKnownIncompatible = true
        owner.cpuID = "14600k"
        await owner.waitForIdle()
        board.synchronize(locale: english)
        #expect(checks == 4 && board.results.count == 1)
        #expect(board.results[0].checks.contains { $0.status == .conditional })
        #expect(board.results[0].status != .compatible && board.results[0].canSelect)
        owner.cpuID = "7600"
        await owner.waitForIdle()
        board.select("tuf-z790-plus-wifi")
        await owner.waitForIdle()
        #expect(owner.configuration.motherboardID.isEmpty && owner.validationMessage != nil)
    }

    // Verify the scenario: unknown Values Visible Until Spec Requirement Is Active.
    @Test func unknownValuesVisibleUntilSpecRequirementIsActive() async {
        let mystery = Part(id: "unknown", name: "Unknown memory", kind: .ram, detail: "", technology: "", resource: "")
        // Exercise the workspace owner with this fixture’s dependencies instead of editing real user work.
        let owner = MyBuildsViewModel(store: MemoryBuildStore(), catalog: [mystery])
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await owner.waitForIdle()
        let ram = ComponentSearchViewModel(kind: .ram, workspace: owner, locale: english)
        ram.hideKnownIncompatible = true
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(ram.results.count == 1 && ram.results[0].status == .unknown)
        ram.filters.setChoice(.integer(32), for: .capacity, selected: true)
        #expect(ram.results.isEmpty && ram.textMatchCount == 1 && ram.totalCount == 1)
        #expect(ram.filters.summaries.contains { $0.detail.contains("unavailable") })
        ram.filters.reset()
        #expect(ram.results.count == 1)
    }

    // Verify the scenario: psu Minimum Is Inclusive And Not Planning Power.
    @Test func psuMinimumIsInclusiveAndNotPlanningPower() async {
        // Exercise the workspace owner with this fixture’s dependencies instead of editing real user work.
        let owner = MyBuildsViewModel(store: MemoryBuildStore(), catalog: ComponentCatalog.legacyParts)
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await owner.waitForIdle()
        let psu = ComponentSearchViewModel(kind: .psu, workspace: owner, locale: english)
        psu.filters.setMinimum("750", for: .minimumWatts)
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(psu.results.count == 2)
        psu.filters.setMinimum("750.1", for: .minimumWatts)
        #expect(psu.results.count == 1)
        psu.filters.setMinimum("900", for: .minimumWatts)
        #expect(psu.results.isEmpty && psu.filters.minimumNotice(for: psu.filters.facets[0]) != nil)
        psu.filters.reset()
        #expect(psu.results.count == 2)
    }

    // Verify the scenario: benchmark Threshold Resolution Ties Chart And Highlight.
    @Test func benchmarkThresholdResolutionTiesChartAndHighlight() {
        // Exercise prepared comparison state directly, so data and selection behavior can be checked
        // without drawing a chart.
        let model = GPUComparisonViewModel(scores: [
            GPUScoreFixture(id: "Beta987", fullHD: 100, quadHD: 40, ultraHD: 20),
            GPUScoreFixture(id: "A", fullHD: 100, quadHD: 60, ultraHD: 30),
            GPUScoreFixture(id: "C", fullHD: 80, quadHD: 60, ultraHD: 25)
        ], locale: english)
        model.selectedGPU = "Beta987"
        model.filters.setMinimum("60", for: .minimumBenchmark)
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(model.filteredResults.map { $0.gpu.id } == ["A", "C"])
        #expect(model.highlightIsHidden && model.selectedGPU == "Beta987")
        #expect(model.plottedResults.count == 3 && model.catalog.count == 3)
        model.resolution = "1080p"
        #expect(model.filteredResults.map { $0.gpu.id } == ["A", "Beta987", "C"])
        #expect(model.filters.criteria[.minimumBenchmark] == .minimum(60) && model.selectedGPU == "Beta987")
        model.query = "Beta987"
        #expect(model.filteredResults.map { $0.gpu.id } == ["Beta987"])
        model.resolution = "4K"
        #expect(model.filteredResults.isEmpty && model.textMatchCount == 1 && model.highlightIsHidden)
        model.filters.reset()
        #expect(model.query == "Beta987" && model.filteredResults.map { $0.gpu.id } == ["Beta987"])
        model.filters.setMinimum("invalid", for: .minimumBenchmark)
        #expect(model.filteredResults.isEmpty)
        model.query = ""
        #expect(model.filters.activeCount == 1 && model.filteredResults.isEmpty)
    }

    // Verify the scenario: benchmark Refresh Keeps Unavailable Minimum And Highlight.
    @Test func benchmarkRefreshKeepsUnavailableMinimumAndHighlight() {
        // Exercise prepared comparison state directly, so data and selection behavior can be checked
        // without drawing a chart.
        let model = GPUComparisonViewModel(scores: GPUScoreFixture.sample, locale: english)
        let selected = model.selectedGPU
        model.filters.setMinimum("150", for: .minimumBenchmark)
        model.replaceDataset(.fixture([GPUScoreFixture(id: "Future GPU", fullHD: 10, quadHD: 8, ultraHD: 5)]))
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(model.filteredResults.isEmpty && model.selectedGPU == selected)
        #expect(model.filters.criteria[.minimumBenchmark] == .minimum(150))
        #expect(model.filters.minimumNotice(for: model.filters.facets[0]) != nil)
        model.updateLocale(Locale(identifier: "fr_FR"))
        #expect(model.filters.criteria[.minimumBenchmark] == .minimum(150))
    }

    // Verify the scenario: learn Category Search Reset And Source Refresh.
    @Test func learnCategorySearchResetAndSourceRefresh() {
        let learn = KnowledgeViewModel(library: GuideArticle.library, locale: english)
        learn.filters.setChoice(.text("BUILD ESSENTIALS"), for: .articleCategory, selected: true)
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(learn.articles.count == 2)
        learn.query = "DDR5"
        #expect(learn.articles.map(\.id) == ["compatibility"])
        learn.filters.setChoice(.text("TECHNOLOGY"), for: .articleCategory, selected: true)
        #expect(learn.filters.activeCount == 1)
        learn.query = ""
        #expect(learn.articles.count == 3)
        learn.query = "raster"
        #expect(learn.textMatchCount > 0 && learn.articles.isEmpty)
        learn.filters.reset()
        #expect(learn.query == "raster" && !learn.articles.isEmpty)
        learn.filters.setChoice(.text("BUILD ESSENTIALS"), for: .articleCategory, selected: true)
        learn.replaceLibrary([])
        #expect(learn.libraryIsEmpty && learn.filters.activeCount == 1)
        #expect(learn.filters.summaries[0].detail.contains("unavailable"))
        learn.replaceLibrary(GuideArticle.library)
        learn.query = ""
        #expect(learn.articles.count == 2)
    }

    // Verify the scenario: indexed Compatibility Exactly Matches Original Lookup Including Duplicate
    // Policy.
    @Test func indexedCompatibilityExactlyMatchesOriginalLookupIncludingDuplicatePolicy() {
        let original = ComponentCatalog.legacyParts
        let duplicate = Part(id: "7600", name: "Duplicate must not win", kind: .cpu, detail: "", technology: "", resource: "")
        let catalog = original + [duplicate]
        let index = BuildCompatibility.CatalogIndex(catalog)
        for configuration in [BuildConfiguration(), BuildConfiguration(cpuID: "7600"), BuildConfiguration(cpuID: "14600k"), BuildConfiguration(cpuID: "unavailable")] {
            for candidate in catalog {
                let old = BuildCompatibility.checks(for: candidate, in: configuration, catalog: catalog)
                let prepared = BuildCompatibility.checks(for: candidate, in: configuration, catalog: index)
                // Compare actual and expected values; the equality check is an assertion, not an
                // assignment.
                #expect(old.count == prepared.count)
                for (first, second) in zip(old, prepared) {
                    #expect(first.id == second.id && first.kinds == second.kinds)
                    #expect(first.status == second.status && first.message == second.message)
                }
            }
        }
        #expect(index.part(.cpu, id: "7600")?.name == original.first { $0.id == "7600" }?.name)
        #expect(index.part(.motherboard, id: "7600") == nil)
    }

    // Verify the scenario: larger Component Workload Caches Compatibility Across Filter Updates.
    @Test func largerComponentWorkloadCachesCompatibilityAcrossFilterUpdates() async {
        let fixtures = (0..<1_000).map { index in
            Part(id: "fixture-ram-\(index)", name: "Fixture RAM \(index)", kind: .ram, detail: "Synthetic memory", technology: "DDR5", resource: "",
                 specifications: .ram(MemorySpecifications(generation: "DDR5", modules: 2, capacityGB: index.isMultiple(of: 2) ? 64 : 32, speed: 4_800, profile: "JEDEC")))
        }
        // Exercise the workspace owner with this fixture’s dependencies instead of editing real user work.
        let owner = MyBuildsViewModel(store: MemoryBuildStore(), catalog: fixtures + ComponentCatalog.legacyParts)
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await owner.waitForIdle()
        owner.cpuID = "7600"
        await owner.waitForIdle()
        var checks = 0
        let start = ProcessInfo.processInfo.systemUptime
        let model = ComponentSearchViewModel(kind: .ram, workspace: owner, locale: english) {
            checks += 1
            return BuildCompatibility.checks(for: $0, in: $1, catalog: $2)
        }
        let prepared = ProcessInfo.processInfo.systemUptime
        model.filters.setChoice(.integer(64), for: .capacity, selected: true)
        for _ in 0..<10 {
            model.query = "Fixture"
            // Compare actual and expected values; the equality check is an assertion, not an assignment.
            #expect(model.results.count == 500)
            model.query = "fixture-ram-998"
            #expect(model.results.map(\.id) == ["fixture-ram-998"])
        }
        let queried = ProcessInfo.processInfo.systemUptime
        // The scoped category has 1,000 synthetic plus two curated RAM options.
        // All query/filter changes above must reuse those initial compatibility evaluations.
        #expect(checks == 1_002)
        owner.cpuID = "14600k"
        await owner.waitForIdle()
        let refreshStart = ProcessInfo.processInfo.systemUptime
        model.synchronize(locale: english)
        let refreshed = ProcessInfo.processInfo.systemUptime
        #expect(checks == 2_004 && model.results.map(\.id) == ["fixture-ram-998"])
        print("FILTER_COMPONENT_WORKLOAD catalog=1012 scoped=1002 preparation_ms=\((prepared-start)*1000) queries=20 combined_query_ms=\((queried-prepared)*1000) build_refresh_ms=\((refreshed-refreshStart)*1000) compatibility_calls=\(checks)")
    }

    // Verify the scenario: larger Combined Filter Workload.
    @Test func largerCombinedFilterWorkload() {
        let fixtures = (0..<5_000).map { index in
            GuideArticle(id: "filter-\(index)", title: "Cooling guide \(index)", category: index.isMultiple(of: 2) ? "Mounting" : "Power",
                         icon: "book", summary: "AM5 installation", body: "Read exact manuals.", source: "", sourceTitle: "")
        }
        // These timings observe in-memory preparation/matching plus assertions. They
        // are not frame-rate, scrolling, memory, energy, or physical-device performance measurements.
        let start = ProcessInfo.processInfo.systemUptime
        let model = KnowledgeViewModel(library: fixtures, locale: english)
        let prepared = ProcessInfo.processInfo.systemUptime
        model.filters.setChoice(.text("Mounting"), for: .articleCategory, selected: true)
        var checksum = 0
        for _ in 0..<10 {
            for query in ["AM5", "guide 4998", "no-match", ""] {
                model.query = query
                checksum += model.articles.count
            }
        }
        let finished = ProcessInfo.processInfo.systemUptime
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(checksum == 50_010 && model.articles.count == 2_500 && model.totalCount == 5_000)
        print("FILTER_WORKLOAD items=5000 queries=40 preparation_ms=\((prepared-start)*1000) combined_query_ms=\((finished-prepared)*1000) checksum=\(checksum)")
    }
}
