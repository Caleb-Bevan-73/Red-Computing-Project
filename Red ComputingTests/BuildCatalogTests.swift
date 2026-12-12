// Verifies catalog coverage, portable identities, partial evidence and large-library presentation.
// Reading these checks: BuildCatalogTests keeps its fixtures and expected outcomes together.
// Each case sets up its own scenario, performs the operation, then asserts the promised behavior.

import Foundation
import Testing
@testable import Red_Computing

@MainActor
struct BuildCatalogTests {
    private let english = Locale(identifier: "en_US")
    // Catalog values or lookups owned by this component; selection rules remain separate.
    private var parts: [Part] { ComponentCatalog.parts }

    // Verify the scenario: comparison Coverage Has No Unclassified Or Duplicated Models.
    @Test func comparisonCoverageHasNoUnclassifiedOrDuplicatedModels() throws {
        let snapshot = try BuildCatalogSupplement.load()
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(ComponentCatalog.loadNotice == nil)
        let cpus = try CPUComparisonDataset.load().catalog
        let gpus = try GPUComparisonDataset.load().catalog
        let cpuIDs = Set(parts.filter { $0.kind == .cpu }.compactMap(\.comparisonID))
        let gpuIDs = Set(parts.filter { $0.kind == .gpu }.compactMap(\.comparisonID))
        #expect(cpuIDs.isDisjoint(with: snapshot.excludedCPU.keys))
        #expect(gpuIDs.isDisjoint(with: snapshot.excludedGPU.keys))
        #expect(cpuIDs.union(snapshot.excludedCPU.keys) == Set(cpus.map(\.id)))
        #expect(gpuIDs.union(snapshot.excludedGPU.keys) == Set(gpus.map(\.id)))
        #expect(cpus.filter { cpuIDs.contains($0.id) }.allSatisfy { $0.category != "laptop" && !($0.socket ?? "").contains("BGA") })
        #expect(gpus.filter { gpuIDs.contains($0.id) }.allSatisfy { !$0.mobile && $0.category != .laptop && $0.aggregate != true })
        #expect(!gpuIDs.contains("amd-radeon-rx-vega-11"))
        #expect(!gpuIDs.contains("intel-arc-graphics-64eu"))
        #expect(!cpuIDs.contains("intel-core-i7-11700b-desktop-tiger-lake-b"))
        #expect(parts.filter { $0.kind == .cpu }.count == 886)
        #expect(parts.filter { $0.kind == .gpu }.count == 816)
        #expect(Set(parts.map(\.id)).count == parts.count)
        for kind in PartKind.allCases { #expect(parts.filter { $0.kind == kind }.count > 2) }
    }

    // Verify the scenario: every Part Remains Portable And Every Legacy Identity Survives.
    @Test func everyPartRemainsPortableAndEveryLegacyIdentitySurvives() throws {
        for old in ComponentCatalog.legacyParts {
            // Require this prerequisite before continuing; failure stops the case rather than using invalid
            // setup data.
            let current = try #require(parts.first { $0.id == old.id && $0.kind == old.kind })
            // Compare actual and expected values; the equality check is an assertion, not an assignment.
            #expect(current.name == old.name && current.specifications == old.specifications)
        }
        for part in parts {
            #expect(BuildTransferCodec.identifier(part.id, category: false))
            var configuration = BuildConfiguration()
            configuration[part.kind] = part.id
            let data = try BuildTransferCodec.data(configuration: configuration, title: part.name,
                                                   sourceVersion: "test", date: Date(timeIntervalSince1970: 0))
            // Decode actual transfer bytes before checking the result, exercising the document validation
            // boundary.
            let restored = BuildTransferCodec.configuration(from: try BuildTransferCodec.decode(data))
            #expect(restored[part.kind] == part.id)
            let persisted = try JSONDecoder().decode(BuildConfiguration.self, from: JSONEncoder().encode(restored))
            #expect(persisted == restored)
        }
    }

    // Verify the scenario: expanded Build Saves Reopens Searches And Shares The Exact Snapshot.
    @Test func expandedBuildSavesReopensSearchesAndSharesTheExactSnapshot() async throws {
        let store = MemoryBuildStore()
        // Exercise the workspace owner with this fixture’s dependencies instead of editing real user work.
        let owner = MyBuildsViewModel(store: store, catalog: parts)
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await owner.waitForIdle()
        // Require this prerequisite before continuing; failure stops the case rather than using invalid
        // setup data.
        let cpu = try #require(parts.first { $0.kind == .cpu && $0.name == "Ryzen 7 9800X3D" })
        let gpu = try #require(parts.first { $0.kind == .gpu && $0.name == "GeForce RTX 5070" })
        let selection: [PartKind: String] = [.cpu: cpu.id, .gpu: gpu.id, .motherboard: "tuf-b650m-plus-wifi",
            .ram: "KF560C30BBEK2-32", .storage: "MZ-V9S4T0BW", .psu: "CP-9020297"]
        for kind in PartKind.allCases {
            owner.select(selection[kind] ?? "", for: kind)
            await owner.waitForIdle()
            // Compare actual and expected values; the equality check is an assertion, not an assignment.
            #expect(owner.configuration[kind] == selection[kind])
        }
        let savedConfiguration = owner.configuration
        #expect(owner.selectedParts.count == 6)
        #expect(owner.compatibilityChecks.contains { $0.status == .unknown })
        owner.save()
        owner.buildName = "Expanded build"
        owner.submitName()
        await owner.waitForIdle()
        let saved = try #require(owner.savedBuilds.first)
        owner.select("", for: .gpu)
        await owner.waitForIdle()
        #expect(owner.savedBuilds.first?.configuration == savedConfiguration)
        let snapshot = try #require(owner.shareSnapshot(savedID: saved.id))
        #expect(snapshot.configuration == savedConfiguration)
        #expect(snapshot.rows.contains { $0.selection == gpu.name })
        let data = try BuildTransferCodec.data(configuration: snapshot.configuration, title: snapshot.title,
                                               sourceVersion: "test", date: snapshot.generatedAt)
        // Decode actual transfer bytes before checking the result, exercising the document validation
        // boundary.
        let imported = BuildTransferCodec.configuration(from: try BuildTransferCodec.decode(data))
        #expect(imported.gpuID == gpu.id && imported.cpuID == cpu.id)
        let search = SavedBuildSearchViewModel()
        search.synchronize(builds: owner.savedBuilds, catalog: parts, locale: english)
        search.query = "9800X3D 5070"
        #expect(search.results.map { $0.build.id } == [saved.id])
        let restored = MyBuildsViewModel(store: store, catalog: parts)
        await restored.waitForIdle()
        restored.openBuild(saved.id)
        await restored.waitForIdle()
        if restored.showingUnsavedChanges {
            restored.discardAndContinue()
            await restored.waitForIdle()
        }
        #expect(restored.configuration.cpuID == cpu.id && restored.configuration.gpuID == gpu.id)
    }

    // Verify the scenario: partial Evidence Rejects Known Conflicts Without Inventing Passes.
    @Test func partialEvidenceRejectsKnownConflictsWithoutInventingPasses() async throws {
        // Exercise the workspace owner with this fixture’s dependencies instead of editing real user work.
        let owner = MyBuildsViewModel(store: MemoryBuildStore(), catalog: parts)
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await owner.waitForIdle()
        // Selecting the CPU later must not permit a known DDR4/DDR5 mismatch now.
        owner.select("tuf-b650m-plus-wifi", for: .motherboard)
        await owner.waitForIdle()
        owner.select("KF432C16BBK2-32", for: .ram)
        await owner.waitForIdle()
        // Record whether the required condition holds; a failed expectation identifies the regression.
        #expect(owner.configuration.cpuID.isEmpty && owner.configuration.ramID.isEmpty)
        #expect(owner.validationMessage != nil)
        let cpuOnly = BuildConfiguration(cpuID: "7600", ramID: "KF432C16BBK2-32")
        #expect(BuildCompatibility.evaluate(cpuOnly, catalog: parts).first { $0.id == "memory" }?.status == .incompatible)
        let boardOnly = BuildConfiguration(motherboardID: "tuf-b650m-plus-wifi", ramID: "KF560C30BBEK2-32")
        #expect(BuildCompatibility.evaluate(boardOnly, catalog: parts).first { $0.id == "memory" }?.status == .unknown)
        owner.select("", for: .motherboard)
        await owner.waitForIdle()
        // Require this prerequisite before continuing; failure stops the case rather than using invalid
        // setup data.
        let cpu = try #require(parts.first { $0.kind == .cpu && $0.name == "Ryzen 7 9800X3D" })
        owner.select(cpu.id, for: .cpu)
        await owner.waitForIdle()
        owner.select("tuf-b550-plus-wifi-ii", for: .motherboard)
        await owner.waitForIdle()
        #expect(owner.configuration.motherboardID.isEmpty && owner.validationMessage != nil)
        owner.select("tuf-b650m-plus-wifi", for: .motherboard)
        await owner.waitForIdle()
        owner.select("KF432C16BBK2-32", for: .ram)
        await owner.waitForIdle()
        #expect(owner.configuration.ramID.isEmpty)
        #expect(owner.compatibilityChecks.first { $0.id == "cpu-board" }?.status == .unknown)
        let agp = try #require(parts.first {
            if case .gpu(let specs) = $0.specifications { return specs.interface == "AGP" }
            return false
        })
        owner.select(agp.id, for: .gpu)
        await owner.waitForIdle()
        #expect(owner.configuration.gpuID.isEmpty && owner.validationMessage != nil)
        let graphics = try #require(parts.first { $0.kind == .gpu && $0.name == "GeForce RTX 5090" })
        owner.select(graphics.id, for: .gpu)
        await owner.waitForIdle()
        owner.select("CP-9020297", for: .psu)
        await owner.waitForIdle()
        #expect(owner.compatibilityChecks.first { $0.id == "power-budget" }?.status == .unknown)
        #expect(owner.compatibilityChecks.first { $0.id == "gpu-power" }?.status == .unknown)
        // An undocumented CPU power allowance must not hide an already known undersized PSU.
        let originalGPU = try #require(parts.first { $0.id == "7800xt" })
        owner.select(originalGPU.id, for: .gpu)
        await owner.waitForIdle()
        owner.select("CP-9020302", for: .psu)
        await owner.waitForIdle()
        #expect(owner.configuration.psuID == "CP-9020297")
    }

    // Verify the scenario: browser Pages And Quick Choices Stay Bounded Without Losing Selection.
    @Test func browserPagesAndQuickChoicesStayBoundedWithoutLosingSelection() async throws {
        let store = MemoryBuildStore()
        // Exercise the workspace owner with this fixture’s dependencies instead of editing real user work.
        let owner = MyBuildsViewModel(store: store, catalog: parts)
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await owner.waitForIdle()
        // Record whether the required condition holds; a failed expectation identifies the regression.
        #expect(owner.quickOptions(for: .cpu).count <= 8)
        #expect(owner.quickOptions(for: .gpu).count <= 8)
        let browser = ComponentSearchViewModel(kind: .cpu, workspace: owner, locale: english)
        #expect(browser.results.count == 886 && browser.visibleResults.count == 30)
        browser.showMoreResults()
        #expect(browser.visibleResults.count == 60)
        // Require this prerequisite before continuing; failure stops the case rather than using invalid
        // setup data.
        let selected = try #require(browser.visibleResults.last)
        browser.select(selected.id)
        await owner.waitForIdle()
        #expect(browser.visibleResults.count == 60)
        #expect(owner.quickOptions(for: .cpu).contains { $0.id == selected.id })
        // Record the pre-action state so later assertions can detect changes that were not requested.
        let before = owner.configuration
        browser.query = "9800X3D"
        #expect(browser.results.count == 1 && browser.visibleResults.count == 1)
        #expect(browser.hiddenSelection != nil && owner.configuration == before)
        browser.filters.setChoice(.text("AM5"), for: .socket, selected: true)
        #expect(browser.results.count == 1)
        browser.filters.reset()
        #expect(browser.query == "9800X3D")
        browser.query = ""
        #expect(browser.visibleResults.count == 30)
        #expect(owner.configuration == before)
    }

    // Verify the scenario: dual Memory Support Uses The Rate For The Selected Generation.
    @Test func dualMemorySupportUsesTheRateForTheSelectedGeneration() throws {
        // Require this prerequisite before continuing; failure stops the case rather than using invalid
        // setup data.
        let cpu = try #require(parts.first { $0.id == "14600k" })
        guard case .cpu(let specs) = cpu.specifications else { Issue.record("Missing CPU specification"); return }
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(specs.memoryGeneration == "DDR4 / DDR5")
        #expect(specs.twoModuleSpeeds?["DDR4"] == 3200 && specs.twoModuleSpeeds?["DDR5"] == 5600)
        let generation = try #require(FilterAdapters.components(.cpu).first { $0.id == .memoryGeneration })
        let option = PartOption(part: cpu, checks: [])
        #expect(Set(generation.facet(in: [option], locale: english).choices.map(\.value)) == [.text("DDR4"), .text("DDR5")])
        #expect(generation.matches(option, criterion: .choices([.text("DDR4")])))
        #expect(generation.matches(option, criterion: .choices([.text("DDR5")])))
        #expect(!generation.matches(option, criterion: .choices([.text("DDR3")])))
        let ram = try #require(parts.first { $0.id == "KF432C16BBK2-32" })
        var fastKit = ram
        fastKit.specifications = .ram(MemorySpecifications(generation: "DDR4", modules: 2, capacityGB: 32,
                                                          speed: 4000, profile: "XMP"))
        let catalog = parts.map { $0.id == ram.id ? fastKit : $0 }
        let build = BuildConfiguration(cpuID: cpu.id, motherboardID: "tuf-b550-plus-wifi-ii", ramID: ram.id)
        // This fixture deliberately has a separately rejected socket pairing.
        // Its independent RAM-speed finding must still use DDR4's 3200 limit.
        #expect(BuildCompatibility.evaluate(build, catalog: catalog).first { $0.id == "memory" }?.status == .conditional)
    }

    // Verify the scenario: pigtail EPS Uses Connector Count Without Inventing Independent Cables.
    @Test func pigtailEPSUsesConnectorCountWithoutInventingIndependentCables() async throws {
        // Require this prerequisite before continuing; failure stops the case rather than using invalid
        // setup data.
        let psu = try #require(parts.first { $0.id == "CP-9020302" })
        guard case .psu(let specs) = psu.specifications else { Issue.record("Missing PSU specification"); return }
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(specs.epsConnectors == 2 && specs.independentEPSCables == 1)
        // Exercise the workspace owner with this fixture’s dependencies instead of editing real user work.
        let owner = MyBuildsViewModel(store: MemoryBuildStore(), catalog: parts)
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await owner.waitForIdle()
        for (kind, id) in [(PartKind.cpu, "7600"), (.gpu, "4070s"), (.motherboard, "tuf-b650-plus-wifi"), (.psu, psu.id)] {
            owner.select(id, for: kind)
            await owner.waitForIdle()
            #expect(owner.configuration[kind] == id)
        }
        #expect(owner.compatibilityChecks.first { $0.id == "board-power" }?.status == .conditional)
        #expect(!owner.compatibilityChecks.contains { $0.status == .incompatible })
    }

    // Verify the scenario: large Catalog Workload Separates Preparation From Typing.
    @Test func largeCatalogWorkloadSeparatesPreparationFromTyping() async {
        // Exercise the workspace owner with this fixture’s dependencies instead of editing real user work.
        let owner = MyBuildsViewModel(store: MemoryBuildStore(), catalog: parts)
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await owner.waitForIdle()
        var evaluations = 0
        let clock = ContinuousClock()
        let start = clock.now
        let browser = ComponentSearchViewModel(kind: .gpu, workspace: owner, locale: english) {
            evaluations += 1
            return BuildCompatibility.checks(for: $0, in: $1, catalog: $2)
        }
        let prepared = clock.now
        let writes = owner.configuration
        for i in 0..<100 { browser.query = i.isMultiple(of: 2) ? "RTX" : "Radeon" }
        let finished = clock.now
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(evaluations == 816)
        #expect(owner.configuration == writes)
        print("Expanded GPU: preparation=\(start.duration(to: prepared)), 100 queries=\(prepared.duration(to: finished)), compatibility evaluations=\(evaluations)")
    }
}
