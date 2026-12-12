// Checks search normalization, field selection, relevance, and independence from the editable draft.
// Reading these checks: SearchTests keeps its fixtures and expected outcomes together.
// Each case sets up its own scenario, performs the operation, then asserts the promised behavior.

import Foundation
import Testing
@testable import Red_Computing

@MainActor
struct SearchTests {
    private let english = Locale(identifier: "en_US")

    // Verify the scenario: literal Normalization And Punctuation Across Locales.
    @Test func literalNormalizationAndPunctuationAcrossLocales() {
        for locale in ["en_US", "fr_FR", "ja_JP"].map(Locale.init(identifier:)) {
            let records = [SearchRecord("sku", primary: ["Café ＡＢ－１２"], fields: ["Mémoire C++ [kit]"], locale: locale)]
            // Compare actual and expected values; the equality check is an assertion, not an assignment.
            #expect(LocalSearch.results(records, query: SearchQuery("  memoire\n AB-12   CAFE ", locale: locale)) == ["sku"])
            #expect(LocalSearch.results(records, query: SearchQuery("C++ [kit]", locale: locale)) == ["sku"])
            #expect(LocalSearch.results(records, query: SearchQuery("ab12", locale: locale)).isEmpty)
            #expect(LocalSearch.results(records, query: SearchQuery(".*", locale: locale)).isEmpty)
            #expect(LocalSearch.results(records, query: SearchQuery("missing cafe", locale: locale)).isEmpty)
            #expect(LocalSearch.results(records, query: SearchQuery(" \n\t ", locale: locale)) == ["sku"])
        }
    }

    // Verify the scenario: relevance Is Small Stable And Restores Source Order.
    @Test func relevanceIsSmallStableAndRestoresSourceOrder() {
        let values = [
            SearchRecord("body", primary: ["Other"], fields: ["Alpha"], locale: english),
            SearchRecord("phrase", primary: ["The Alpha Board"], fields: [], locale: english),
            SearchRecord("exact", primary: ["Alpha"], fields: [], locale: english),
            SearchRecord("prefix", primary: ["Alpha Pro"], fields: [], locale: english),
            SearchRecord("exact-tie", primary: ["ALPHA"], fields: [], locale: english)
        ]
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(LocalSearch.results(values, query: SearchQuery("alpha", locale: english)) ==
                ["exact", "exact-tie", "phrase", "prefix", "body"])
        #expect(LocalSearch.results(values, query: SearchQuery("", locale: english)) ==
                ["body", "phrase", "exact", "prefix", "exact-tie"])
    }

    // Verify the scenario: synthetic Future Descriptor Uses The Same Matcher.
    @Test func syntheticFutureDescriptorUsesTheSameMatcher() {
        let future = SearchRecord("future-cooling", primary: ["Cooler-7"], fields: ["Cooling", "AM5 mounting"], locale: english)
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(LocalSearch.results([future], query: SearchQuery("mounting cooling", locale: english)) == ["future-cooling"])
        #expect(LocalSearch.results([future], query: SearchQuery("cooler7", locale: english)).isEmpty)
    }

    // Verify the scenario: component Adapter Uses Actual Metadata And Keeps SK Us Distinct.
    @Test func componentAdapterUsesActualMetadataAndKeepsSKUsDistinct() {
        let records = ComponentCatalog.legacyParts.map { SearchAdapters.component($0, locale: english) }
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(LocalSearch.results(records, query: SearchQuery("processor AM5", locale: english)).map(\.id) == ["7600"])
        #expect(LocalSearch.results(records, query: SearchQuery("KF548C38BBK2-32", locale: english)).map(\.id) == ["KF548C38BBK2-32"])
        #expect(LocalSearch.results(records, query: SearchQuery("KF548C38BBK232", locale: english)).isEmpty)
        #expect(LocalSearch.results(records, query: SearchQuery("NVIDIA graphics", locale: english)).map(\.id) == ["4070s"])
    }

    // Verify the scenario: text Changes Do Not Recheck Compatibility Or Write Workspace.
    @Test func textChangesDoNotRecheckCompatibilityOrWriteWorkspace() async {
        let store = MemoryBuildStore()
        // Exercise the workspace owner with this fixture’s dependencies instead of editing real user work.
        let owner = MyBuildsViewModel(store: store, catalog: ComponentCatalog.legacyParts)
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await owner.waitForIdle()
        owner.cpuID = "7600"
        await owner.waitForIdle()
        var evaluations = 0
        let search = ComponentSearchViewModel(kind: .motherboard, workspace: owner, locale: english) {
            evaluations += 1
            return BuildCompatibility.checks(for: $0, in: $1, catalog: $2)
        }
        let initialEvaluations = evaluations
        let writes = store.savedWorkspaces.count
        search.query = "Z790"
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(search.results.count == 1 && search.results[0].canSelect == false)
        search.hideKnownIncompatible = true
        #expect(search.textMatchCount == 1 && search.results.isEmpty)
        search.query = "no-match"
        #expect(search.textMatchCount == 0)
        search.query = "Z790"
        search.hideKnownIncompatible = false
        #expect(evaluations == initialEvaluations)
        #expect(store.savedWorkspaces.count == writes)
        #expect(owner.configuration == BuildConfiguration(cpuID: "7600"))
        owner.cpuID = "14600k"
        await owner.waitForIdle()
        search.synchronize(locale: english)
        #expect(search.query == "Z790")
        #expect(evaluations == initialEvaluations + 2)
        #expect(search.results.count == 1 && search.results[0].canSelect)
        #expect(search.results[0].checks.contains { $0.status == .conditional })
        #expect(search.results[0].status != .compatible)
        // Even a stale selectable search result cannot bypass current domain validation.
        owner.cpuID = "7600"
        await owner.waitForIdle()
        search.select("tuf-z790-plus-wifi")
        await owner.waitForIdle()
        #expect(owner.configuration.motherboardID.isEmpty && owner.cpuID == "7600")
        #expect(owner.validationMessage != nil)
    }

    // Verify the scenario: hidden Selection Is Retained Until Explicit Removal.
    @Test func hiddenSelectionIsRetainedUntilExplicitRemoval() async {
        let store = MemoryBuildStore()
        // Exercise the workspace owner with this fixture’s dependencies instead of editing real user work.
        let owner = MyBuildsViewModel(store: store, catalog: ComponentCatalog.legacyParts)
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await owner.waitForIdle()
        owner.cpuID = "7600"
        await owner.waitForIdle()
        let search = ComponentSearchViewModel(kind: .cpu, workspace: owner, locale: english)
        search.query = "Core"
        search.hideKnownIncompatible = true
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(search.hiddenSelection == "Ryzen 5 7600")
        #expect(owner.cpuID == "7600")
        search.query = " \n "
        #expect(search.results.count == 2 && search.hiddenSelection == nil)
        #expect(owner.cpuID == "7600")
        search.select("")
        await owner.waitForIdle()
        #expect(owner.cpuID.isEmpty)
    }

    // Verify the scenario: deferred Category Session Prepares Only When Opened And Retains Query.
    @Test func deferredCategorySessionPreparesOnlyWhenOpenedAndRetainsQuery() async {
        // Exercise the workspace owner with this fixture’s dependencies instead of editing real user work.
        let owner = MyBuildsViewModel(store: MemoryBuildStore(), catalog: ComponentCatalog.legacyParts)
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await owner.waitForIdle()
        var evaluations = 0
        let search = ComponentSearchViewModel(kind: .motherboard, workspace: owner, locale: english, prepareImmediately: false) {
            evaluations += 1
            return BuildCompatibility.checks(for: $0, in: $1, catalog: $2)
        }
        search.query = "Z790"
        search.hideKnownIncompatible = true
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(evaluations == 0)
        search.synchronize(locale: english)
        #expect(evaluations == 2 && search.query == "Z790" && search.hideKnownIncompatible)
        search.synchronize(locale: english)
        #expect(evaluations == 2)
        search.synchronize(locale: Locale(identifier: "fr_FR"))
        #expect(evaluations == 2)
    }

    // Verify the scenario: unknown Options Remain Selectable And Unverified Under Filter.
    @Test func unknownOptionsRemainSelectableAndUnverifiedUnderFilter() async {
        let unknown = Part(id: "mystery-board", name: "Mystery board", kind: .motherboard,
                           detail: "Synthetic descriptor", technology: "Undocumented", resource: "")
        // Exercise the workspace owner with this fixture’s dependencies instead of editing real user work.
        let owner = MyBuildsViewModel(store: MemoryBuildStore(), catalog: ComponentCatalog.legacyParts + [unknown])
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await owner.waitForIdle()
        let search = ComponentSearchViewModel(kind: .motherboard, workspace: owner, locale: english)
        search.query = "mystery"
        search.hideKnownIncompatible = true
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(search.results.count == 1)
        #expect(search.results[0].canSelect && search.results[0].status == .unknown)
    }

    // Verify the scenario: empty Sources Are Distinct From No Matches.
    @Test func emptySourcesAreDistinctFromNoMatches() async {
        // Exercise the workspace owner with this fixture’s dependencies instead of editing real user work.
        let owner = MyBuildsViewModel(store: MemoryBuildStore(), catalog: [])
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await owner.waitForIdle()
        let components = ComponentSearchViewModel(kind: .cpu, workspace: owner)
        components.query = "CPU"
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(components.totalCount == 0 && components.textMatchCount == 0 && components.results.isEmpty)
        let learn = KnowledgeViewModel(library: [])
        learn.query = "guide"
        #expect(learn.libraryIsEmpty && learn.articles.isEmpty)
        // Exercise prepared comparison state directly, so data and selection behavior can be checked
        // without drawing a chart.
        let gpu = GPUComparisonViewModel(scores: [])
        gpu.query = "RTX"
        #expect(gpu.filteredResults.isEmpty && gpu.plottedResults.isEmpty)
        let saved = SavedBuildSearchViewModel()
        saved.synchronize(builds: [], catalog: [], locale: english)
        #expect(saved.results.isEmpty)
    }

    // Verify the scenario: saved Search Uses Snapshots UUI Ds And Protected Opening.
    @Test func savedSearchUsesSnapshotsUUIDsAndProtectedOpening() async throws {
        // Give this fixture a fresh identity instead of depending on an existing persisted record.
        let a = SavedBuild(id: UUID(), name: "Café PC", configuration: BuildConfiguration(cpuID: "7600"))
        let b = SavedBuild(id: UUID(), name: "Café PC", configuration: BuildConfiguration(cpuID: "14600k"))
        let missing = SavedBuild(id: UUID(), name: "Legacy", configuration: BuildConfiguration(cpuID: "obsolete-cpu"))
        let store = MemoryBuildStore()
        store.workspace = BuildWorkspace(savedBuilds: [a, b, missing], configuration: a.configuration, activeBuildID: a.id)
        // Exercise the workspace owner with this fixture’s dependencies instead of editing real user work.
        let owner = MyBuildsViewModel(store: store, catalog: ComponentCatalog.legacyParts)
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await owner.waitForIdle()
        owner.gpuID = "7800xt"
        await owner.waitForIdle()
        let dirty = owner.configuration
        let writes = store.savedWorkspaces.count
        let search = SavedBuildSearchViewModel()
        search.synchronize(builds: owner.savedBuilds, catalog: owner.catalogParts, locale: english)
        search.query = "cafe"
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(search.results.map(\.id) == [a.id, b.id])
        search.query = "7800xt"
        #expect(search.results.isEmpty)
        search.query = "obsolete-cpu"
        #expect(search.results.map(\.id) == [missing.id])
        #expect(search.results[0].selectionSummary.contains("Unavailable component: obsolete-cpu"))
        search.query = "14600k"
        #expect(search.results.map(\.id) == [b.id])
        #expect(store.savedWorkspaces.count == writes)
        owner.openBuild(try #require(search.results.first).id)
        await owner.waitForIdle()
        #expect(owner.showingUnsavedChanges)
        owner.cancelSwitch()
        #expect(owner.configuration == dirty && owner.activeBuildID == a.id && owner.hasUnsavedChanges)
        #expect(search.query == "14600k")
        search.query = ""
        #expect(search.results.map(\.id) == [a.id, b.id, missing.id])
    }

    // Verify the scenario: saved Index Invalidates For New Snapshots Catalog And Locale.
    @Test func savedIndexInvalidatesForNewSnapshotsCatalogAndLocale() async throws {
        // Exercise the workspace owner with this fixture’s dependencies instead of editing real user work.
        let owner = MyBuildsViewModel(store: MemoryBuildStore(), catalog: ComponentCatalog.legacyParts)
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await owner.waitForIdle()
        let search = SavedBuildSearchViewModel()
        search.query = "newtoken"
        search.synchronize(builds: [], catalog: owner.catalogParts, locale: english)
        // Record whether the required condition holds; a failed expectation identifies the regression.
        #expect(search.results.isEmpty)
        let id = try await owner.importBuild(BuildConfiguration(cpuID: "7600"), name: "newtoken")
        search.synchronize(builds: owner.savedBuilds, catalog: owner.catalogParts, locale: english)
        #expect(search.results.map(\.id) == [id])
        search.query = "UpdatedCatalogName"
        let renamed = owner.catalogParts.map { part -> Part in
            guard part.id == "7600" else { return part }
            return Part(id: part.id, name: "UpdatedCatalogName", kind: part.kind, detail: part.detail,
                        technology: part.technology, resource: part.resource, specifications: part.specifications)
        }
        search.synchronize(builds: owner.savedBuilds, catalog: renamed, locale: Locale(identifier: "fr_FR"))
        #expect(search.results.map(\.id) == [id])
        #expect(search.results[0].selectionSummary.contains("UpdatedCatalogName"))
        let localeFixture = SavedBuild(id: id, name: "Istanbul", configuration: BuildConfiguration())
        search.query = "istanbul"
        search.synchronize(builds: [localeFixture], catalog: renamed, locale: english)
        #expect(search.results.map(\.id) == [id])
        search.synchronize(builds: [localeFixture], catalog: renamed, locale: Locale(identifier: "tr_TR"))
        #expect(search.results.isEmpty)
        search.query = "UpdatedCatalogName"
        search.synchronize(builds: [], catalog: renamed, locale: english)
        #expect(search.results.isEmpty && search.query == "UpdatedCatalogName")
    }

    // Verify the scenario: retained Foreign References Remain Discoverable As Unverified.
    @Test func retainedForeignReferencesRemainDiscoverableAsUnverified() {
        var configuration = BuildConfiguration()
        configuration.transferRetention = TransferRetention(entries: [
            PortableComponent(fields: ["category": .string("cooling"), "nameHint": .string("Sender cooler"),
                "product": .object(["namespace": .string("future.catalog"), "id": .string("COOLER-7")])])
        ])
        // Give this fixture a fresh identity instead of depending on an existing persisted record.
        let saved = SavedBuild(id: UUID(), name: "Future", configuration: configuration)
        let search = SavedBuildSearchViewModel()
        search.synchronize(builds: [saved], catalog: ComponentCatalog.legacyParts, locale: english)
        search.query = "cooler-7 cooling"
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(search.results.map(\.id) == [saved.id])
        #expect(search.results[0].selectionSummary.contains("Unverified"))
    }

    // Verify the scenario: learn Category Terms Replacement And Locale Invalidation.
    @Test func learnCategoryTermsReplacementAndLocaleInvalidation() {
        let learn = KnowledgeViewModel(library: GuideArticle.library, locale: english)
        learn.query = "DDR5 essentials"
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(learn.articles.map(\.id) == ["compatibility"])
        learn.query = "frames technology"
        #expect(learn.articles.map(\.id) == ["features"])
        learn.query = "no-such-article"
        #expect(!learn.libraryIsEmpty && learn.articles.isEmpty)
        let article = GuideArticle(id: "turkish", title: "Istanbul", category: "City", icon: "book",
            summary: "A guide", body: "Local information", source: "", sourceTitle: "")
        learn.replaceLibrary([article])
        learn.query = "istanbul"
        #expect(learn.articles.map(\.id) == ["turkish"])
        learn.updateLocale(Locale(identifier: "tr_TR"))
        #expect(learn.articles.isEmpty)
        learn.query = "ıstanbul"
        #expect(learn.articles.map(\.id) == ["turkish"])
        learn.query = " \t "
        #expect(learn.articles.map(\.id) == ["turkish"])
    }

    // Verify the scenario: gpu Preserves FPS Order Query And Hidden Highlight.
    @Test func gpuPreservesFPSOrderQueryAndHiddenHighlight() {
        // Exercise prepared comparison state directly, so data and selection behavior can be checked
        // without drawing a chart.
        let model = GPUComparisonViewModel(scores: [
            GPUScoreFixture(id: "RTX 3070", fullHD: 50, quadHD: 40, ultraHD: 20),
            GPUScoreFixture(id: "RTX 4070", fullHD: 80, quadHD: 40, ultraHD: 30),
            GPUScoreFixture(id: "RX 6800", fullHD: 90, quadHD: 60, ultraHD: 35)
        ], locale: english)
        model.selectedGPU = "RTX 3070"
        model.query = "RTX"
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(model.filteredResults.map { $0.gpu.id } == ["RTX 3070", "RTX 4070"])
        model.resolution = "1080p"
        #expect(model.query == "RTX" && model.filteredResults.map { $0.gpu.id } == ["RTX 4070", "RTX 3070"])
        model.query = "4070"
        #expect(model.highlightIsHidden && model.selectedGPU == "RTX 3070")
        #expect(model.catalog.count == 3 && model.plottedResults.count == 3)
        model.query = ""
        #expect(model.filteredResults.map { $0.gpu.id } == ["RX 6800", "RTX 4070", "RTX 3070"])
        #expect(!model.highlightIsHidden && model.selectedGPU == "RTX 3070")
        model.query = "ampere"
        #expect(model.filteredResults.map { $0.gpu.id } == ["RTX 3070"])
        model.updateLocale(Locale(identifier: "fr_FR"))
        #expect(model.query == "ampere" && model.filteredResults.map { $0.gpu.id } == ["RTX 3070"])
    }

    // Verify the scenario: gpu Source Replacement Keeps Query And Never Remaps Editor Products.
    @Test func gpuSourceReplacementKeepsQueryAndNeverRemapsEditorProducts() {
        // Exercise prepared comparison state directly, so data and selection behavior can be checked
        // without drawing a chart.
        let gpu = GPUComparisonViewModel(scores: GPUScoreFixture.sample, locale: english)
        gpu.query = "4070"
        let selected = gpu.selectedGPU
        gpu.replaceDataset(.fixture([GPUScoreFixture(id: "RTX 4070 Ti", fullHD: 100, quadHD: 80, ultraHD: 40)]))
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(gpu.query == "4070" && gpu.filteredResults.map { $0.gpu.id } == ["RTX 4070 Ti"])
        #expect(gpu.selectedGPU == selected && gpu.selectedRecord == nil)
        #expect(!ComponentCatalog.legacyParts.map(\.id).contains("RTX 4070 Ti"))
        let localeFixture = GPUComparisonViewModel(scores: [
            GPUScoreFixture(id: "RTX I", fullHD: 1, quadHD: 1, ultraHD: 1)
        ], locale: english)
        localeFixture.query = "rtx i"
        #expect(localeFixture.filteredResults.count == 1)
        localeFixture.updateLocale(Locale(identifier: "tr_TR"))
        #expect(localeFixture.filteredResults.isEmpty)
    }

    // Verify the scenario: representative Search Workloads.
    @Test func representativeSearchWorkloads() {
        let start = ProcessInfo.processInfo.systemUptime
        let parts = ComponentCatalog.legacyParts.map { SearchAdapters.component($0, locale: english) }
        let benchmarks = GPUComparisonDataset.fixture(GPUScoreFixture.sample).catalog.map { SearchAdapters.gpu($0, locale: english) }
        let guides = GuideArticle.library.map { SearchAdapters.article($0, locale: english) }
        let currentPrepared = ProcessInfo.processInfo.systemUptime
        var checksum = 0
        for _ in 0..<100 {
            checksum += LocalSearch.results(parts, query: SearchQuery("DDR5", locale: english)).count
            checksum += LocalSearch.results(benchmarks, query: SearchQuery("RTX", locale: english)).count
            checksum += LocalSearch.results(guides, query: SearchQuery("build", locale: english)).count
        }
        let currentDone = ProcessInfo.processInfo.systemUptime
        let articles = (0..<5_000).map { index in
            GuideArticle(id: "fixture-\(index)", title: "Guide \(index)", category: "Future cooling",
                icon: "book", summary: "AM5 installation and mounting", body: String(repeating: "Read exact manuals. ", count: 12),
                source: "", sourceTitle: "")
        }
        let largeStart = ProcessInfo.processInfo.systemUptime
        let large = KnowledgeViewModel(library: articles, locale: english)
        let largePrepared = ProcessInfo.processInfo.systemUptime
        for _ in 0..<5 {
            for query in ["cooling am5", "Guide 4999", "mounting manuals", "no-match", "   "] {
                large.query = query
                checksum += large.articles.count
            }
        }
        let largeDone = ProcessInfo.processInfo.systemUptime
        large.query = "Guide 4999"
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(large.articles.map(\.id) == ["fixture-4999"])
        let builds = (0..<1_000).map { index in
            SavedBuild(id: UUID(), name: "Fixture \(index)",
                       configuration: BuildConfiguration(cpuID: index.isMultiple(of: 2) ? "7600" : "14600k"))
        }
        let savedStart = ProcessInfo.processInfo.systemUptime
        let saved = SavedBuildSearchViewModel()
        saved.synchronize(builds: builds, catalog: ComponentCatalog.legacyParts, locale: english)
        let savedPrepared = ProcessInfo.processInfo.systemUptime
        saved.query = "14600k"
        let savedDone = ProcessInfo.processInfo.systemUptime
        #expect(saved.results.count == 500)
        #expect(checksum > 0)
        print("SEARCH_WORKLOAD current_items=64 preparation_ms=\((currentPrepared-start)*1000) queries=300 total_query_ms=\((currentDone-currentPrepared)*1000)")
        print("SEARCH_WORKLOAD articles=5000 body_characters=240 preparation_ms=\((largePrepared-largeStart)*1000) queries=25 total_query_ms=\((largeDone-largePrepared)*1000)")
        print("SEARCH_WORKLOAD saved_builds=1000 preparation_ms=\((savedPrepared-savedStart)*1000) queries=1 query_ms=\((savedDone-savedPrepared)*1000)")
    }
}
