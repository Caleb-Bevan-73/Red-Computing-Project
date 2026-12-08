// Checks named snapshot operations and protection of unsaved draft changes.

import Foundation
import Testing
@testable import Red_Computing

@MainActor
struct SavedBuildsTests {
    private func makeModel(_ store: MemoryBuildStore) async -> MyBuildsViewModel {
        let model = MyBuildsViewModel(store: store, catalog: ComponentCatalog.parts)
        await model.waitForIdle()
        return model
    }

    private func nameAndSave(_ model: MyBuildsViewModel, _ name: String) async {
        model.save()
        await model.waitForIdle()
        model.buildName = name
        model.submitName()
        await model.waitForIdle()
    }

    @Test func savedBuildsAreIndependentAndCopiesHaveUniqueIDs() async throws {
        let store = MemoryBuildStore()
        let model = await makeModel(store)
        model.cpuID = "7600"
        await model.waitForIdle()
        await nameAndSave(model, "Build A")
        let a = try #require(model.savedBuilds.first)
        #expect(a.configuration.gpuID.isEmpty)
        model.newBuild()
        await model.waitForIdle()
        #expect(model.configuration == BuildConfiguration())
        model.gpuID = "4070s"
        await model.waitForIdle()
        #expect(model.savedBuilds.first == a)
        model.openBuild(a.id)
        await model.waitForIdle()
        #expect(model.showingUnsavedChanges)
        model.cancelSwitch()
        #expect(model.gpuID == "4070s" && model.hasUnsavedChanges)
        model.openBuild(a.id)
        await model.waitForIdle()
        model.discardAndContinue()
        await model.waitForIdle()
        #expect(model.cpuID == "7600" && model.gpuID.isEmpty)
        model.gpuID = "7800xt"
        await model.waitForIdle()
        #expect(model.savedBuilds.first == a)
        model.save()
        await model.waitForIdle()
        #expect(model.savedBuilds.count == 1)
        #expect(model.savedBuilds[0].configuration.gpuID == "7800xt")
        model.cpuID = "14600k"
        await model.waitForIdle()
        model.saveAsNew()
        model.buildName = "Build A"
        model.submitName()
        await model.waitForIdle()
        #expect(model.savedBuilds.count == 2)
        #expect(Set(model.savedBuilds.map(\.id)).count == 2)
        #expect(model.savedBuilds[0].configuration.cpuID == "7600")
        #expect(model.activeBuildID == model.savedBuilds[1].id)
        #expect(!model.hasUnsavedChanges)
    }

    @Test func namingAndSwitchCancellationPreserveWork() async throws {
        let store = MemoryBuildStore()
        let model = await makeModel(store)
        await nameAndSave(model, "Empty Build")
        let empty = try #require(model.savedBuilds.first)
        #expect(empty.configuration == BuildConfiguration())
        model.newBuild()
        await model.waitForIdle()
        model.cpuID = "7600"
        await model.waitForIdle()
        model.openBuild(empty.id)
        await model.waitForIdle()
        model.saveAndContinue()
        await model.waitForIdle()
        #expect(model.showingNamePrompt)
        model.buildName = "   "
        model.submitName()
        await model.waitForIdle()
        #expect(model.showingNamePrompt && model.savedBuilds.count == 1)
        model.cancelNaming()
        #expect(model.cpuID == "7600" && model.activeBuildID == nil)
        model.openBuild(empty.id)
        await model.waitForIdle()
        model.saveAndContinue()
        await model.waitForIdle()
        model.buildName = "  Partial  "
        model.submitName()
        await model.waitForIdle()
        #expect(model.activeBuildID == empty.id)
        #expect(model.savedBuilds.last?.name == "Partial")
        #expect(model.savedBuilds.last?.configuration.cpuID == "7600")
        model.gpuID = "4070s"
        await model.waitForIdle()
        model.newBuild()
        await model.waitForIdle()
        model.saveAndContinue()
        await model.waitForIdle()
        #expect(model.activeBuildID == nil && model.configuration == BuildConfiguration())
        #expect(model.savedBuilds.first?.configuration.gpuID == "4070s")
    }

    @Test func saveFailuresNeverSwitchOrMutateSavedBuilds() async throws {
        let store = MemoryBuildStore()
        let model = await makeModel(store)
        model.cpuID = "7600"
        await model.waitForIdle()
        await nameAndSave(model, "Original")
        let original = try #require(model.savedBuilds.first)
        model.gpuID = "4070s"
        await model.waitForIdle()
        let draft = model.configuration
        store.failWrites = true
        model.newBuild()
        await model.waitForIdle()
        model.saveAndContinue()
        await model.waitForIdle()
        #expect(model.configuration == draft && model.activeBuildID == original.id)
        #expect(model.savedBuilds.first == original && model.errorMessage != nil)
        model.newBuild()
        await model.waitForIdle()
        model.discardAndContinue()
        await model.waitForIdle()
        #expect(model.configuration == draft)
        model.saveAsNew()
        model.buildName = "Copy"
        model.submitName()
        await model.waitForIdle()
        #expect(model.showingNamePrompt && model.savedBuilds.count == 1)
        model.cancelNaming()
        #expect(model.configuration == draft)
        store.failWrites = false
        model.save()
        await model.waitForIdle()
        #expect(model.savedBuilds[0].configuration == draft)
    }

    @Test func unnamedSaveFailureAndLoadFailurePreserveWork() async {
        let store = MemoryBuildStore()
        let model = await makeModel(store)
        model.cpuID = "7600"
        await model.waitForIdle()
        model.newBuild()
        await model.waitForIdle()
        model.saveAndContinue()
        await model.waitForIdle()
        model.buildName = "Partial"
        store.failWrites = true
        model.submitName()
        await model.waitForIdle()
        #expect(model.showingNamePrompt && model.savedBuilds.isEmpty)
        #expect(model.cpuID == "7600" && model.activeBuildID == nil)
        model.cancelNaming()
        store.failReads = true
        let failed = await makeModel(store)
        #expect(!failed.storageAvailable && failed.errorMessage != nil)
        failed.gpuID = "4070s"
        await failed.waitForIdle()
        let diskBefore = store.workspace
        failed.save()
        await failed.waitForIdle()
        #expect(store.workspace == diskBefore)
        store.failReads = false
        failed.retryLoad()
        await failed.waitForIdle()
        #expect(failed.availability == .choosingRecovery && failed.gpuID == "4070s")
        #expect(failed.recovery?.drafts.count == 2)
    }

    @Test func failedOpenPreservesDraft() async throws {
        let store = MemoryBuildStore()
        let model = await makeModel(store)
        model.cpuID = "7600"
        await model.waitForIdle()
        await nameAndSave(model, "A")
        model.gpuID = "4070s"
        await model.waitForIdle()
        let draft = model.configuration
        model.openBuild(UUID())
        await model.waitForIdle()
        model.discardAndContinue()
        await model.waitForIdle()
        #expect(model.configuration == draft && model.errorMessage != nil)
        let unavailable = SavedBuild(id: UUID(), name: "Old parts",
                                     configuration: BuildConfiguration(cpuID: "missing"))
        store.workspace.savedBuilds.append(unavailable)
        let restored = await makeModel(store)
        restored.openBuild(unavailable.id)
        await restored.waitForIdle()
        restored.discardAndContinue()
        await restored.waitForIdle()
        #expect(restored.configuration.cpuID == "missing")
        #expect(restored.compatibilityChecks.contains { $0.id == "missing-CPU" && $0.status == .unknown })
    }

    @Test func operationFeedbackReportsOnlyCompletedActions() async throws {
        let store = MemoryBuildStore()
        let model = await makeModel(store)
        model.cpuID = "7600"
        await model.waitForIdle()
        await nameAndSave(model, "Partial")
        let firstFeedback = try #require(model.operationFeedback)
        #expect(firstFeedback.message == "Saved Partial.")
        model.save()
        await model.waitForIdle()
        #expect(model.operationFeedback?.id != firstFeedback.id)
        model.gpuID = "4070s"
        await model.waitForIdle()
        #expect(model.operationFeedback == nil)
        store.failWrites = true
        model.newBuild()
        await model.waitForIdle()
        model.saveAndContinue()
        await model.waitForIdle()
        #expect(model.operationFeedback == nil)
        #expect(model.cpuID == "7600" && model.gpuID == "4070s")
        store.failWrites = false
        model.newBuild()
        await model.waitForIdle()
        model.discardAndContinue()
        await model.waitForIdle()
        #expect(model.operationFeedback?.message == "New build opened.")
        model.openBuild(try #require(model.savedBuilds.first?.id))
        await model.waitForIdle()
        #expect(model.operationFeedback?.message == "Opened Partial.")
    }

    @Test func localStoreRoundTripMigrationAndCorruption() async throws {
        let fixture = try WorkspaceTestFixture()
        defer { fixture.cleanup() }
        fixture.defaults.set("7600", forKey: "selectedCPU")
        let store = fixture.store()
        let model = MyBuildsViewModel(store: store, catalog: ComponentCatalog.parts)
        await model.waitForIdle()
        #expect(model.cpuID == "7600" && model.savedBuilds.isEmpty)
        await nameAndSave(model, "Migrated")
        model.gpuID = "7800xt"
        await model.waitForIdle()
        let restored = MyBuildsViewModel(store: fixture.store(), catalog: ComponentCatalog.parts)
        await restored.waitForIdle()
        #expect(restored.savedBuilds == model.savedBuilds)
        #expect(restored.activeBuildID == model.activeBuildID)
        #expect(restored.configuration == model.configuration && restored.hasUnsavedChanges)
        #expect(restored.savedBuilds[0].configuration.gpuID.isEmpty)
        let invalid = Data("not valid JSON".utf8)
        fixture.defaults.set(invalid, forKey: "buildWorkspace.v1")
        #expect(try await fixture.store().load().workspace == modelWorkspace(model))
        try invalid.write(to: fixture.directory.appendingPathComponent("workspace.json"))
        let broken = MyBuildsViewModel(store: fixture.store(), catalog: ComponentCatalog.parts)
        await broken.waitForIdle()
        #expect(!broken.storageAvailable)
        broken.cpuID = "14600k"
        await broken.waitForIdle()
        broken.save()
        #expect(try Data(contentsOf: fixture.directory.appendingPathComponent("workspace.json")) == invalid)
    }

    private func modelWorkspace(_ model: MyBuildsViewModel) -> BuildWorkspace {
        BuildWorkspace(savedBuilds: model.savedBuilds, configuration: model.configuration, activeBuildID: model.activeBuildID)
    }
}
