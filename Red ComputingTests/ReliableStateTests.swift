// Checks workspace state transitions under delayed saves, failures, conflicts, and recovery.
// Reading these checks: ReliableStateTests keeps its fixtures and expected outcomes together.
// Each case sets up its own scenario, performs the operation, then asserts the promised behavior.

import Foundation
import Testing
@testable import Red_Computing

@MainActor
struct ReliableStateTests {
    private func model(_ store: MemoryBuildStore) async -> MyBuildsViewModel {
        // Exercise the workspace owner with this fixture’s dependencies instead of editing real user work.
        let model = MyBuildsViewModel(store: store, catalog: ComponentCatalog.parts)
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await model.waitForIdle()
        return model
    }

    // Verify the scenario: retry Without Scratch Restores Full Stored Workspace.
    @Test func retryWithoutScratchRestoresFullStoredWorkspace() async throws {
        let store = MemoryBuildStore()
        // Give this fixture a fresh identity instead of depending on an existing persisted record.
        let id = UUID()
        store.workspace = BuildWorkspace(
            savedBuilds: [SavedBuild(id: id, name: "A", configuration: BuildConfiguration(cpuID: "7600"))],
            configuration: BuildConfiguration(cpuID: "7600", gpuID: "4070s"), activeBuildID: id)
        store.failReads = true
        let vm = await model(store)
        store.failReads = false
        vm.retryLoad()
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await vm.waitForIdle()
        // Record whether the required condition holds; a failed expectation identifies the regression.
        #expect(vm.storageAvailable)
        #expect(vm.configuration == store.workspace.configuration)
        #expect(vm.activeBuildID == id && vm.hasUnsavedChanges)
    }

    // Verify the scenario: scratch Retry Requires Choice And Retains Both Across Reconstruction.
    @Test func scratchRetryRequiresChoiceAndRetainsBothAcrossReconstruction() async throws {
        let store = MemoryBuildStore()
        store.workspace = BuildWorkspace(configuration: BuildConfiguration(cpuID: "7600"))
        store.failReads = true
        let vm = await model(store)
        vm.gpuID = "4070s"
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await vm.waitForIdle()
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(vm.draftPersistence == .recoveryKept)
        #expect(store.workspace.configuration.cpuID == "7600")
        store.failReads = false
        vm.retryLoad()
        await vm.waitForIdle()
        #expect(vm.availability == .choosingRecovery)
        #expect(vm.recovery?.drafts.count == 2)
        vm.retryLoad()
        await vm.waitForIdle()
        #expect(vm.recovery?.drafts.count == 2)
        let reconstructed = await model(store)
        #expect(reconstructed.availability == .choosingRecovery)
        // Require this prerequisite before continuing; failure stops the case rather than using invalid
        // setup data.
        let scratch = try #require(reconstructed.recovery?.drafts.first { $0.workspace.configuration.gpuID == "4070s" })
        reconstructed.resumeRecovery(scratch.id)
        await reconstructed.waitForIdle()
        #expect(reconstructed.storageAvailable && reconstructed.gpuID == "4070s" && reconstructed.cpuID.isEmpty)
        #expect(reconstructed.recovery?.drafts.contains { $0.workspace.configuration.cpuID == "7600" } == true)
        let again = await model(store)
        #expect(again.gpuID == "4070s" && again.storageAvailable)
        #expect(again.recovery?.drafts.count == 2)
    }

    // Verify the scenario: failed Scratch Protection Reports Memory Only And Never Touches Primary.
    @Test func failedScratchProtectionReportsMemoryOnlyAndNeverTouchesPrimary() async throws {
        let store = MemoryBuildStore()
        store.failReads = true
        store.failRecoveryWrites = true
        let vm = await model(store)
        vm.cpuID = "7600"
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await vm.waitForIdle()
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(vm.draftPersistence == .memoryOnly)
        #expect(store.savedWorkspaces.isEmpty)
        #expect(vm.loadError != nil && vm.draftError != nil)
        store.failRecoveryWrites = false
        vm.retryDraftSave()
        await vm.waitForIdle()
        #expect(vm.draftPersistence == .recoveryKept)
        #expect(vm.loadError != nil)
        #expect(store.recovery?.drafts.first?.workspace.configuration.cpuID == "7600")
    }

    // Verify the scenario: failed Recovery Commit Does Not Drop Either Alternative.
    @Test func failedRecoveryCommitDoesNotDropEitherAlternative() async throws {
        let store = MemoryBuildStore()
        store.failReads = true
        let vm = await model(store)
        vm.cpuID = "7600"
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await vm.waitForIdle()
        store.failReads = false
        vm.retryLoad()
        await vm.waitForIdle()
        // Require this prerequisite before continuing; failure stops the case rather than using invalid
        // setup data.
        let choice = try #require(vm.recovery?.drafts.first?.id)
        store.failWrites = true
        vm.resumeRecovery(choice)
        await vm.waitForIdle()
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(vm.availability == .choosingRecovery)
        #expect(vm.recoveryError != nil)
        #expect(store.recovery?.drafts.count == 2)
        store.failWrites = false
        vm.resumeRecovery(choice)
        await vm.waitForIdle()
        #expect(vm.storageAvailable)
    }

    // Verify the scenario: draft Failure Remains Visible When Naming And Validation Change.
    @Test func draftFailureRemainsVisibleWhenNamingAndValidationChange() async throws {
        let store = MemoryBuildStore()
        let vm = await model(store)
        store.failWrites = true
        vm.cpuID = "7600"
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await vm.waitForIdle()
        let error = vm.draftError
        vm.saveAsNew()
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(vm.draftError == error)
        vm.cancelNaming()
        vm.select("not-in-catalog", for: .gpu)
        #expect(vm.draftError == error && vm.validationMessage != nil)
        store.failWrites = false
        vm.retryDraftSave()
        await vm.waitForIdle()
        #expect(vm.draftError == nil)
        #expect(vm.validationMessage != nil)
        #expect(vm.hasUnsavedChanges && vm.statusText.contains("not saved to a named"))
    }

    // Verify the scenario: writes Are Ordered And Older Completion Cannot Mark New Edits Kept.
    @Test func writesAreOrderedAndOlderCompletionCannotMarkNewEditsKept() async throws {
        let store = MemoryBuildStore()
        let vm = await model(store)
        store.pauseNextWrite = true
        vm.cpuID = "7600"
        // Wait for the controlled storage suspension, never a timing sleep.
        for _ in 0..<100 where store.suspendedWrite == nil { await Task.yield() }
        // Require this prerequisite before continuing; failure stops the case rather than using invalid
        // setup data.
        let gate = try #require(store.suspendedWrite)
        store.suspendedWrite = nil
        vm.gpuID = "4070s"
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(vm.draftPersistence == .saving)
        #expect(store.savedWorkspaces.isEmpty)
        gate.resume()
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await vm.waitForIdle()
        #expect(store.savedWorkspaces.map(\.configuration) == [
            BuildConfiguration(cpuID: "7600"),
            BuildConfiguration(cpuID: "7600", gpuID: "4070s")
        ])
        #expect(vm.draftPersistence == .kept)
        #expect(store.workspace.configuration == vm.configuration)
    }

    // Verify the scenario: save And Continue Uses One Commit And Failure Cannot Replay Switch.
    @Test func saveAndContinueUsesOneCommitAndFailureCannotReplaySwitch() async throws {
        let store = MemoryBuildStore()
        let vm = await model(store)
        vm.cpuID = "7600"
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await vm.waitForIdle()
        vm.newBuild()
        vm.saveAndContinue()
        vm.buildName = "Named"
        store.failWrites = true
        vm.submitName()
        await vm.waitForIdle()
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(vm.showingNamePrompt && vm.buildName == "Named")
        #expect(vm.cpuID == "7600" && vm.savedBuilds.isEmpty)
        store.failWrites = false
        vm.submitName() // Retry only saves; the failed pending switch was cleared.
        await vm.waitForIdle()
        #expect(vm.cpuID == "7600" && vm.savedBuilds.count == 1)
        vm.gpuID = "4070s"
        await vm.waitForIdle()
        // Record the pre-action state so later assertions can detect changes that were not requested.
        let before = store.savedWorkspaces.count
        vm.newBuild()
        vm.saveAndContinue()
        await vm.waitForIdle()
        #expect(store.savedWorkspaces.count == before + 1)
        #expect(vm.configuration == BuildConfiguration() && vm.activeBuildID == nil)
        #expect(vm.savedBuilds.first?.configuration.gpuID == "4070s")
    }

    // Verify the scenario: repeated Submit While Commit Suspended Does Not Duplicate Snapshots.
    @Test func repeatedSubmitWhileCommitSuspendedDoesNotDuplicateSnapshots() async throws {
        let store = MemoryBuildStore()
        let vm = await model(store)
        vm.saveAsNew()
        vm.buildName = "One"
        store.pauseNextWrite = true
        vm.submitName()
        for _ in 0..<100 where store.suspendedWrite == nil { await Task.yield() }
        // Require this prerequisite before continuing; failure stops the case rather than using invalid
        // setup data.
        let gate = try #require(store.suspendedWrite)
        store.suspendedWrite = nil
        vm.submitName()
        vm.saveAsNew()
        vm.newBuild()
        vm.cancelNaming() // In-flight commit cannot be undone by dismissing a sheet.
        gate.resume()
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await vm.waitForIdle()
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(vm.savedBuilds.count == 1)
        #expect(!vm.showingNamePrompt && !vm.showingUnsavedChanges)
        #expect(store.savedWorkspaces.count == 1)
    }

    // Verify the scenario: backup Warning Does Not Turn Committed Save Into Failure.
    @Test func backupWarningDoesNotTurnCommittedSaveIntoFailure() async throws {
        let store = MemoryBuildStore()
        let vm = await model(store)
        store.backupNeedsRepair = true
        vm.saveAsNew()
        vm.buildName = "Kept"
        vm.submitName()
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await vm.waitForIdle()
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(vm.savedBuilds.count == 1 && !vm.showingNamePrompt)
        #expect(vm.operationFeedback?.message == "Saved Kept.")
        #expect(vm.backupWarning != nil && vm.commitError == nil)
        vm.retryBackup()
        await vm.waitForIdle()
        #expect(vm.backupWarning == nil)
    }

    // Verify the scenario: unavailable Selections Survive Opening Copying And Removal.
    @Test func unavailableSelectionsSurviveOpeningCopyingAndRemoval() async throws {
        let store = MemoryBuildStore()
        // Give this fixture a fresh identity instead of depending on an existing persisted record.
        let saved = SavedBuild(id: UUID(), name: "Old", configuration: BuildConfiguration(cpuID: "missing"))
        store.workspace = BuildWorkspace(savedBuilds: [saved], configuration: saved.configuration, activeBuildID: saved.id)
        let vm = await model(store)
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(vm.cpuID == "missing")
        #expect(vm.unavailableSelection(for: .cpu) == "missing")
        #expect(vm.compatibilityChecks.contains { $0.id == "missing-CPU" && $0.status == .unknown })
        vm.saveAsNew()
        vm.buildName = "Copy"
        vm.submitName()
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await vm.waitForIdle()
        #expect(vm.savedBuilds.count == 2 && vm.savedBuilds.last?.configuration.cpuID == "missing")
        vm.select("", for: .cpu)
        await vm.waitForIdle()
        #expect(vm.cpuID.isEmpty && vm.savedBuilds.last?.configuration.cpuID == "missing")
    }

    // Verify the scenario: pending Modal Decisions Are Not Restored.
    @Test func pendingModalDecisionsAreNotRestored() async throws {
        let store = MemoryBuildStore()
        let vm = await model(store)
        vm.cpuID = "7600"
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await vm.waitForIdle()
        vm.newBuild()
        vm.saveAndContinue()
        vm.buildName = "Not committed"
        let again = await model(store)
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(again.cpuID == "7600" && again.savedBuilds.isEmpty)
        #expect(!again.showingNamePrompt && !again.showingUnsavedChanges && again.buildName.isEmpty)
    }

    // Verify the scenario: empty Library Is Distinct From No Search Matches.
    @Test func emptyLibraryIsDistinctFromNoSearchMatches() {
        let empty = KnowledgeViewModel(library: [])
        // Record whether the required condition holds; a failed expectation identifies the regression.
        #expect(empty.libraryIsEmpty)
        let library = KnowledgeViewModel()
        library.query = "no-match"
        #expect(!library.libraryIsEmpty && library.articles.isEmpty)
    }
    // Verify the scenario: primary Draft Failure Protects Work And Retry Resolves Only That Draft.
    @Test func primaryDraftFailureProtectsWorkAndRetryResolvesOnlyThatDraft() async throws {
        let store = MemoryBuildStore()
        let vm = await model(store)
        store.failWrites = true
        vm.cpuID = "7600"
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await vm.waitForIdle()
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(vm.draftPersistence == .recoveryKept && vm.draftError != nil)
        #expect(store.workspace.configuration.cpuID.isEmpty)
        #expect(store.recovery?.drafts.first?.workspace.configuration.cpuID == "7600")
        store.failWrites = false
        vm.retryDraftSave()
        await vm.waitForIdle()
        #expect(vm.draftPersistence == .kept && vm.draftError == nil)
        #expect(store.recovery?.needsChoice == false)
        #expect(store.workspace.configuration.cpuID == "7600")
        #expect(vm.savedBuilds.isEmpty)
        let reconstructed = await model(store)
        #expect(reconstructed.storageAvailable && reconstructed.cpuID == "7600")
    }

    // Verify the scenario: both Write Failures Report Memory Only And Relevant Retry Recovers.
    @Test func bothWriteFailuresReportMemoryOnlyAndRelevantRetryRecovers() async throws {
        let store = MemoryBuildStore()
        let vm = await model(store)
        store.failWrites = true
        store.failRecoveryWrites = true
        vm.gpuID = "4070s"
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await vm.waitForIdle()
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(vm.draftPersistence == .memoryOnly)
        #expect(vm.draftError != nil && vm.recoveryError != nil)
        store.failWrites = false
        store.failRecoveryWrites = false
        vm.retryDraftSave()
        await vm.waitForIdle()
        #expect(vm.draftPersistence == .kept)
        #expect(vm.draftError == nil && vm.recoveryError == nil)
    }

    // Verify the scenario: outside Dialog And Sheet Dismissal Cannot Replay Pending Switch.
    @Test func outsideDialogAndSheetDismissalCannotReplayPendingSwitch() async throws {
        let store = MemoryBuildStore()
        let vm = await model(store)
        vm.cpuID = "7600"
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await vm.waitForIdle()
        vm.newBuild()
        vm.showingUnsavedChanges = false
        vm.switchDialogDidDismiss()
        vm.saveAndContinue()
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(!vm.showingNamePrompt && vm.cpuID == "7600")
        vm.newBuild()
        vm.saveAndContinue()
        vm.buildName = "Canceled by dismissal"
        vm.showingNamePrompt = false
        vm.submitName()
        await vm.waitForIdle()
        #expect(vm.cpuID == "7600" && vm.savedBuilds.isEmpty)
    }

    // Verify the scenario: unsuccessful Snapshot Does Not Misreport An Already Kept Draft.
    @Test func unsuccessfulSnapshotDoesNotMisreportAnAlreadyKeptDraft() async throws {
        let store = MemoryBuildStore()
        let vm = await model(store)
        vm.cpuID = "7600"
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await vm.waitForIdle()
        store.failWrites = true
        vm.saveAsNew()
        vm.buildName = "No snapshot yet"
        vm.submitName()
        await vm.waitForIdle()
        // Record whether the required condition holds; a failed expectation identifies the regression.
        #expect(vm.commitError != nil && vm.savedBuilds.isEmpty)
        #expect(vm.draftPersistence == .kept && vm.hasUnsavedChanges)
    }

    // Verify the scenario: alternatives Remain Until Explicit Successful Removal.
    @Test func alternativesRemainUntilExplicitSuccessfulRemoval() async throws {
        let store = MemoryBuildStore()
        var archive = WorkspaceRecovery()
        archive.updateCurrent(BuildWorkspace(configuration: BuildConfiguration(cpuID: "7600")))
        store.recovery = archive
        let vm = await model(store)
        // Require this prerequisite before continuing; failure stops the case rather than using invalid
        // setup data.
        let choice = try #require(vm.recovery?.drafts.first?.id)
        vm.resumeRecovery(choice)
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await vm.waitForIdle()
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(vm.storageAvailable && vm.recovery?.drafts.count == 2)
        store.failRecoveryRemoval = true
        vm.discardOtherRecoveryWorkspaces()
        await vm.waitForIdle()
        #expect(vm.recovery != nil && vm.recoveryError != nil)
        store.failRecoveryRemoval = false
        vm.discardOtherRecoveryWorkspaces()
        await vm.waitForIdle()
        #expect(vm.recovery == nil && store.recovery == nil)
        #expect(vm.cpuID == "7600")
    }

    // Verify the scenario: recovery Only Retry Updates Protection Without Claiming Primary Saved.
    @Test(arguments: [false, true])
    func recoveryOnlyRetryUpdatesProtectionWithoutClaimingPrimarySaved(primaryUnavailable: Bool) async throws {
        let store = MemoryBuildStore()
        store.failReads = primaryUnavailable
        let vm = await model(store)
        store.failWrites = true
        store.failRecoveryWrites = true
        vm.cpuID = "7600"
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await vm.waitForIdle()
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(vm.draftPersistence == .memoryOnly)
        store.failRecoveryWrites = false
        vm.retryRecoveryProtection()
        await vm.waitForIdle()
        #expect(vm.draftPersistence == .recoveryKept)
        #expect(vm.recoveryError == nil)
        #expect(store.workspace.configuration.cpuID.isEmpty)
        #expect(store.recovery?.drafts.contains { $0.workspace == BuildWorkspace(configuration: BuildConfiguration(cpuID: "7600")) } == true)
        #expect(primaryUnavailable ? vm.loadError != nil && vm.draftError == nil : vm.draftError != nil)
    }

    // Verify the scenario: recovery Read Retry Preserves Previously Active Alternative.
    @Test func recoveryReadRetryPreservesPreviouslyActiveAlternative() async throws {
        // Create isolated workspace files for this scenario; the test owns their cleanup.
        let f = try WorkspaceTestFixture()
        // Run fixture cleanup when this scope exits, including an early exit caused by a thrown error.
        defer { f.cleanup() }
        let store = f.store()
        _ = try await store.load()
        let original = BuildWorkspace(configuration: BuildConfiguration(cpuID: "7600"))
        var archive = WorkspaceRecovery()
        archive.updateCurrent(original)
        archive.needsChoice = false
        // Require this prerequisite before continuing; failure stops the case rather than using invalid
        // setup data.
        let originalID = try #require(archive.activeID)
        try await store.writeRecovery(archive)
        let io = FaultWorkspaceFiles()
        io.failReads(from: "recovery.json")
        // Exercise the workspace owner with this fixture’s dependencies instead of editing real user work.
        let vm = MyBuildsViewModel(store: f.store(files: io), catalog: ComponentCatalog.parts)
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await vm.waitForIdle()
        // Record whether the required condition holds; a failed expectation identifies the regression.
        #expect(vm.recoveryError != nil && vm.storageAvailable)
        vm.gpuID = "4070s"
        await vm.waitForIdle()
        io.failReads(from: "recovery.json", enabled: false)
        vm.retryRecoveryProtection()
        await vm.waitForIdle()
        #expect(vm.availability == .choosingRecovery)
        let protected = try #require(try await store.readRecovery())
        #expect(protected.drafts.first { $0.id == originalID }?.workspace == original)
        #expect(protected.drafts.contains { $0.workspace.configuration.gpuID == "4070s" })
        #expect(protected.drafts.count == 2)
    }

    // Verify the scenario: interrupted Recovery Bookkeeping Retains Both On Disk.
    @Test func interruptedRecoveryBookkeepingRetainsBothOnDisk() async throws {
        // Create isolated workspace files for this scenario; the test owns their cleanup.
        let f = try WorkspaceTestFixture()
        // Run fixture cleanup when this scope exits, including an early exit caused by a thrown error.
        defer { f.cleanup() }
        let io = FaultWorkspaceFiles()
        _ = try await f.store().load()
        io.failReads(from: "workspace.json")
        // Exercise the workspace owner with this fixture’s dependencies instead of editing real user work.
        let vm = MyBuildsViewModel(store: f.store(files: io), catalog: ComponentCatalog.parts)
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await vm.waitForIdle()
        vm.cpuID = "7600"
        await vm.waitForIdle() // recovery write 1
        io.failReads(from: "workspace.json", enabled: false)
        vm.retryLoad()
        await vm.waitForIdle() // recovery write 2
        io.failWrite(to: "recovery.json", ordinal: 4)
        // Require this prerequisite before continuing; failure stops the case rather than using invalid
        // setup data.
        let id = try #require(vm.recovery?.drafts.first?.id)
        vm.resumeRecovery(id) // write 3, primary commit, failed final bookkeeping 4
        await vm.waitForIdle()
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(vm.storageAvailable && vm.cpuID == "7600" && vm.recoveryError != nil)
        let next = MyBuildsViewModel(store: f.store(), catalog: ComponentCatalog.parts)
        await next.waitForIdle()
        #expect(next.availability == .choosingRecovery)
        #expect(next.recovery?.drafts.count == 2)
        #expect(next.recovery?.drafts.contains { $0.workspace.configuration.cpuID == "7600" } == true)
    }

}
