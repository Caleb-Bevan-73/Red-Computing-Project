// Checks migration, atomic workspace commits, backup handling, and recovery persistence.
// Reading these checks: WorkspaceStorageTests keeps its fixtures and expected outcomes together.
// Each case sets up its own scenario, performs the operation, then asserts the promised behavior.

import Foundation
import Testing
@testable import Red_Computing

@MainActor
struct WorkspaceStorageTests {
    private func bytes(_ fixture: WorkspaceTestFixture, _ name: String) throws -> Data {
        try Data(contentsOf: fixture.directory.appendingPathComponent(name))
    }

    private func write(_ data: Data, _ fixture: WorkspaceTestFixture, _ name: String) throws {
        try FileManager.default.createDirectory(at: fixture.directory, withIntermediateDirectories: true)
        try data.write(to: fixture.directory.appendingPathComponent(name), options: .atomic)
    }

    private func workspace(in data: Data) throws -> BuildWorkspace {
        struct Envelope: Decodable { let workspace: BuildWorkspace }
        return try JSONDecoder().decode(Envelope.self, from: data).workspace
    }

    // Verify the scenario: migration Preserves Snapshots Draft Active ID And Legacy Bytes.
    @Test func migrationPreservesSnapshotsDraftActiveIDAndLegacyBytes() async throws {
        // Create isolated workspace files for this scenario; the test owns their cleanup.
        let f = try WorkspaceTestFixture()
        // Run fixture cleanup when this scope exits, including an early exit caused by a thrown error.
        defer { f.cleanup() }
        // Give this fixture a fresh identity instead of depending on an existing persisted record.
        let id = UUID()
        let original = BuildWorkspace(
            savedBuilds: [SavedBuild(id: id, name: "Original", configuration: BuildConfiguration(cpuID: "7600"))],
            configuration: BuildConfiguration(cpuID: "7600", gpuID: "unavailable-gpu"),
            activeBuildID: id)
        let legacy = try JSONEncoder().encode(original)
        f.defaults.set(legacy, forKey: "buildWorkspace.v1")
        let loaded = try await f.store().load()
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(loaded.workspace == original)
        #expect(try bytes(f, "backup.json") == bytes(f, "workspace.json"))
        #expect(f.defaults.data(forKey: "buildWorkspace.v1") == legacy)
        f.defaults.set(Data("bad".utf8), forKey: "buildWorkspace.v1")
        #expect(try await f.store().load().workspace == original)
    }

    // Verify the scenario: interrupted Migration Is Repeatable.
    @Test(arguments: ["migration.json", "workspace.json", "manifest.json"])
    func interruptedMigrationIsRepeatable(failure: String) async throws {
        // Create isolated workspace files for this scenario; the test owns their cleanup.
        let f = try WorkspaceTestFixture()
        // Run fixture cleanup when this scope exits, including an early exit caused by a thrown error.
        defer { f.cleanup() }
        f.defaults.set("7600", forKey: "selectedCPU")
        let io = FaultWorkspaceFiles()
        if failure == "manifest.json" {
            io.failWrite(to: failure, ordinal: 2) // Primary exists, final marker failed.
        } else { io.failWrites(to: failure) }
        await #expect(throws: BuildStoreError.writeFailed) { _ = try await f.store(files: io).load() }
        let loaded = try await f.store().load()
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(loaded.workspace.configuration.cpuID == "7600")
        #expect(loaded.workspace.savedBuilds.isEmpty)
        let again = try await f.store().load()
        #expect(again.id == loaded.id)
        #expect(f.defaults.string(forKey: "selectedCPU") == "7600")
    }

    // Verify the scenario: pending Journal Wins Over Changed Legacy Data.
    @Test func pendingJournalWinsOverChangedLegacyData() async throws {
        // Create isolated workspace files for this scenario; the test owns their cleanup.
        let f = try WorkspaceTestFixture()
        // Run fixture cleanup when this scope exits, including an early exit caused by a thrown error.
        defer { f.cleanup() }
        let io = FaultWorkspaceFiles()
        io.failWrites(to: "workspace.json")
        f.defaults.set("7600", forKey: "selectedCPU")
        await #expect(throws: BuildStoreError.writeFailed) { _ = try await f.store(files: io).load() }
        f.defaults.set("14600k", forKey: "selectedCPU")
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(try await f.store().load().workspace.configuration.cpuID == "7600")
    }

    // Verify the scenario: established Missing Primary Never Reimports Legacy.
    @Test func establishedMissingPrimaryNeverReimportsLegacy() async throws {
        // Create isolated workspace files for this scenario; the test owns their cleanup.
        let f = try WorkspaceTestFixture()
        // Run fixture cleanup when this scope exits, including an early exit caused by a thrown error.
        defer { f.cleanup() }
        f.defaults.set("7600", forKey: "selectedCPU")
        _ = try await f.store().load()
        try FileManager.default.removeItem(at: f.directory.appendingPathComponent("workspace.json"))
        await #expect(throws: BuildStoreError.missingWorkspace) { _ = try await f.store().load() }
        // Record whether the required condition holds; a failed expectation identifies the regression.
        #expect(await f.store().hasValidBackup())
    }

    // Verify the scenario: corrupt Legacy Data Is Preserved Without Initializing Empty Storage.
    @Test func corruptLegacyDataIsPreservedWithoutInitializingEmptyStorage() async throws {
        // Create isolated workspace files for this scenario; the test owns their cleanup.
        let f = try WorkspaceTestFixture()
        // Run fixture cleanup when this scope exits, including an early exit caused by a thrown error.
        defer { f.cleanup() }
        let invalid = Data("{bad".utf8)
        f.defaults.set(invalid, forKey: "buildWorkspace.v1")
        await #expect(throws: BuildStoreError.invalidData) { _ = try await f.store().load() }
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(f.defaults.data(forKey: "buildWorkspace.v1") == invalid)
        #expect(!FileManager.default.fileExists(atPath: f.directory.appendingPathComponent("workspace.json").path))
    }

    // Verify the scenario: primary Read Failure Is Not A New Installation.
    @Test func primaryReadFailureIsNotANewInstallation() async throws {
        // Create isolated workspace files for this scenario; the test owns their cleanup.
        let f = try WorkspaceTestFixture()
        // Run fixture cleanup when this scope exits, including an early exit caused by a thrown error.
        defer { f.cleanup() }
        let io = FaultWorkspaceFiles()
        io.failReads(from: "workspace.json")
        await #expect(throws: BuildStoreError.readFailed) { _ = try await f.store(files: io).load() }
        // Record whether the required condition holds; a failed expectation identifies the regression.
        #expect(!FileManager.default.fileExists(atPath: f.directory.appendingPathComponent("migration.json").path))
    }

    // Verify the scenario: future Primary Blocks Loading Saving And Backup Restoration.
    @Test func futurePrimaryBlocksLoadingSavingAndBackupRestoration() async throws {
        // Create isolated workspace files for this scenario; the test owns their cleanup.
        let f = try WorkspaceTestFixture()
        // Run fixture cleanup when this scope exits, including an early exit caused by a thrown error.
        defer { f.cleanup() }
        let store = f.store()
        let initial = try await store.load()
        let future = Data(#"{"version":99,"futureData":"preserve me"}"#.utf8)
        try write(future, f, "workspace.json")
        await #expect(throws: BuildStoreError.unsupportedVersion(99)) { _ = try await store.load() }
        await #expect(throws: BuildStoreError.changedOnDisk) {
            _ = try await store.save(BuildWorkspace(), replacing: initial.id)
        }
        await #expect(throws: BuildStoreError.unsupportedVersion(99)) { _ = try await store.restoreBackup() }
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(try bytes(f, "workspace.json") == future)
    }

    // Verify the scenario: future Manifest And Recovery Are Never Overwritten.
    @Test func futureManifestAndRecoveryAreNeverOverwritten() async throws {
        // Create isolated workspace files for this scenario; the test owns their cleanup.
        let f = try WorkspaceTestFixture()
        // Run fixture cleanup when this scope exits, including an early exit caused by a thrown error.
        defer { f.cleanup() }
        let future = Data(#"{"version":99}"#.utf8)
        try write(future, f, "manifest.json")
        await #expect(throws: BuildStoreError.unsupportedVersion(99)) { _ = try await f.store().load() }
        try write(future, f, "recovery.json")
        var recovery = WorkspaceRecovery()
        recovery.updateCurrent(BuildWorkspace())
        await #expect(throws: BuildStoreError.unsupportedVersion(99)) { try await f.store().writeRecovery(recovery) }
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(try bytes(f, "recovery.json") == future)
        #expect(try bytes(f, "manifest.json") == future)
    }

    // Verify the scenario: structural Validation Rejects Duplicate I Ds Names And Dangling Active
    // References.
    @Test func structuralValidationRejectsDuplicateIDsNamesAndDanglingActiveReferences() async throws {
        // Create isolated workspace files for this scenario; the test owns their cleanup.
        let f = try WorkspaceTestFixture()
        // Run fixture cleanup when this scope exits, including an early exit caused by a thrown error.
        defer { f.cleanup() }
        let store = f.store()
        let initial = try await store.load()
        // Give this fixture a fresh identity instead of depending on an existing persisted record.
        let snapshot = SavedBuild(id: UUID(), name: "A", configuration: BuildConfiguration())
        let invalid = [
            BuildWorkspace(savedBuilds: [snapshot, snapshot]),
            BuildWorkspace(savedBuilds: [SavedBuild(id: UUID(), name: "  ", configuration: BuildConfiguration())]),
            BuildWorkspace(activeBuildID: UUID())
        ]
        for workspace in invalid {
            await #expect(throws: BuildStoreError.invalidData) { _ = try await store.save(workspace, replacing: initial.id) }
        }
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(try await store.load().id == initial.id)
    }

    // Verify the scenario: backup Rotates Only Validated Prior Primary And Restoration Preserves Raw
    // Original.
    @Test func backupRotatesOnlyValidatedPriorPrimaryAndRestorationPreservesRawOriginal() async throws {
        // Create isolated workspace files for this scenario; the test owns their cleanup.
        let f = try WorkspaceTestFixture()
        // Run fixture cleanup when this scope exits, including an early exit caused by a thrown error.
        defer { f.cleanup() }
        let store = f.store()
        let initial = try await store.load()
        let first = BuildWorkspace(configuration: BuildConfiguration(cpuID: "7600"))
        let second = BuildWorkspace(configuration: BuildConfiguration(cpuID: "7600", gpuID: "4070s"))
        let one = try await store.save(first, replacing: initial.id)
        _ = try await store.save(second, replacing: one.id)
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(try workspace(in: bytes(f, "backup.json")) == first)
        let invalid = Data("broken primary".utf8)
        try write(invalid, f, "workspace.json")
        await #expect(throws: BuildStoreError.invalidData) { _ = try await store.load() }
        let restored = try await store.restoreBackup()
        #expect(restored.workspace == first)
        let preserved = try FileManager.default.contentsOfDirectory(at: f.directory, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("preserved-") }
        #expect(preserved.count == 1)
        #expect(try Data(contentsOf: #require(preserved.first)) == invalid)
    }

    // Verify the scenario: primary Write Failure Leaves Primary And Backup Unchanged.
    @Test func primaryWriteFailureLeavesPrimaryAndBackupUnchanged() async throws {
        // Create isolated workspace files for this scenario; the test owns their cleanup.
        let f = try WorkspaceTestFixture()
        // Run fixture cleanup when this scope exits, including an early exit caused by a thrown error.
        defer { f.cleanup() }
        let io = FaultWorkspaceFiles()
        let store = f.store(files: io)
        let initial = try await store.load()
        let primary = try bytes(f, "workspace.json")
        let backup = try bytes(f, "backup.json")
        io.failWrites(to: "workspace.json")
        await #expect(throws: BuildStoreError.writeFailed) {
            _ = try await store.save(BuildWorkspace(configuration: BuildConfiguration(cpuID: "7600")), replacing: initial.id)
        }
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(try bytes(f, "workspace.json") == primary)
        #expect(try bytes(f, "backup.json") == backup)
        io.failWrites(to: "workspace.json", enabled: false)
        _ = try await store.save(BuildWorkspace(), replacing: initial.id)
    }

    // Verify the scenario: committed Workspace Survives Backup Failure And Repair.
    @Test func committedWorkspaceSurvivesBackupFailureAndRepair() async throws {
        // Create isolated workspace files for this scenario; the test owns their cleanup.
        let f = try WorkspaceTestFixture()
        // Run fixture cleanup when this scope exits, including an early exit caused by a thrown error.
        defer { f.cleanup() }
        let io = FaultWorkspaceFiles()
        let store = f.store(files: io)
        let initial = try await store.load()
        let backup = try bytes(f, "backup.json")
        io.failWrites(to: "backup.json")
        let changed = BuildWorkspace(configuration: BuildConfiguration(cpuID: "7600"))
        let outcome = try await store.save(changed, replacing: initial.id)
        // Record whether the required condition holds; a failed expectation identifies the regression.
        #expect(outcome.backupNeedsRepair)
        #expect(try await f.store().load().workspace == changed)
        #expect(try bytes(f, "backup.json") == backup)
        io.failWrites(to: "backup.json", enabled: false)
        try await store.repairBackup()
        #expect(try workspace(in: bytes(f, "backup.json")) == changed)
    }

    // Verify the scenario: missing Backup Warning Survives Reload And Future Backup Is Protected.
    @Test func missingBackupWarningSurvivesReloadAndFutureBackupIsProtected() async throws {
        // Create isolated workspace files for this scenario; the test owns their cleanup.
        let f = try WorkspaceTestFixture()
        // Run fixture cleanup when this scope exits, including an early exit caused by a thrown error.
        defer { f.cleanup() }
        let io = FaultWorkspaceFiles()
        io.failWrites(to: "backup.json")
        let initial = try await f.store(files: io).load()
        // Record whether the required condition holds; a failed expectation identifies the regression.
        #expect(initial.backupNeedsRepair)
        #expect(try await f.store().load().backupNeedsRepair)
        let future = Data(#"{"version":99,"futureBackup":true}"#.utf8)
        try write(future, f, "backup.json")
        let store = f.store()
        let loaded = try await store.load()
        let outcome = try await store.save(BuildWorkspace(), replacing: loaded.id)
        #expect(outcome.backupNeedsRepair)
        #expect(try bytes(f, "backup.json") == future)
    }

    // Verify the scenario: stale Independent Owner Cannot Overwrite Committed Workspace.
    @Test func staleIndependentOwnerCannotOverwriteCommittedWorkspace() async throws {
        // Create isolated workspace files for this scenario; the test owns their cleanup.
        let f = try WorkspaceTestFixture()
        // Run fixture cleanup when this scope exits, including an early exit caused by a thrown error.
        defer { f.cleanup() }
        let a = f.store()
        let b = f.store()
        let first = try await a.load()
        let stale = try await b.load()
        let changed = BuildWorkspace(configuration: BuildConfiguration(cpuID: "7600"))
        _ = try await a.save(changed, replacing: first.id)
        await #expect(throws: BuildStoreError.changedOnDisk) { _ = try await b.save(BuildWorkspace(), replacing: stale.id) }
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(try await a.load().workspace == changed)
    }

    // Verify the scenario: malformed Backup Cannot Be Restored And Primary Remains Untouched.
    @Test func malformedBackupCannotBeRestoredAndPrimaryRemainsUntouched() async throws {
        // Create isolated workspace files for this scenario; the test owns their cleanup.
        let f = try WorkspaceTestFixture()
        // Run fixture cleanup when this scope exits, including an early exit caused by a thrown error.
        defer { f.cleanup() }
        let store = f.store()
        _ = try await store.load()
        let primary = try bytes(f, "workspace.json")
        try write(Data("bad backup".utf8), f, "backup.json")
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(await store.hasValidBackup() == false)
        await #expect(throws: BuildStoreError.invalidData) { _ = try await store.restoreBackup() }
        #expect(try bytes(f, "workspace.json") == primary)
    }

    // Verify the scenario: recovery Choices Round Trip And Damaged Recovery Is Preserved.
    @Test func recoveryChoicesRoundTripAndDamagedRecoveryIsPreserved() async throws {
        // Create isolated workspace files for this scenario; the test owns their cleanup.
        let f = try WorkspaceTestFixture()
        // Run fixture cleanup when this scope exits, including an early exit caused by a thrown error.
        defer { f.cleanup() }
        let store = f.store()
        var recovery = WorkspaceRecovery()
        recovery.updateCurrent(BuildWorkspace(configuration: BuildConfiguration(cpuID: "missing")))
        _ = recovery.retain(BuildWorkspace(configuration: BuildConfiguration(gpuID: "4070s")), label: "Stored workspace")
        _ = recovery.retain(BuildWorkspace(configuration: BuildConfiguration(gpuID: "4070s")), label: "Same retry")
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(recovery.drafts.count == 2)
        try await store.writeRecovery(recovery)
        #expect(try await f.store().readRecovery() == recovery)
        let bad = Data("bad recovery".utf8)
        try write(bad, f, "recovery.json")
        await #expect(throws: BuildStoreError.invalidData) { try await store.writeRecovery(recovery) }
        #expect(try bytes(f, "recovery.json") == bad)
    }
    // Verify the scenario: corrupt Manifest Can Restore Backup Without Discarding Raw Metadata.
    @Test func corruptManifestCanRestoreBackupWithoutDiscardingRawMetadata() async throws {
        // Create isolated workspace files for this scenario; the test owns their cleanup.
        let f = try WorkspaceTestFixture()
        // Run fixture cleanup when this scope exits, including an early exit caused by a thrown error.
        defer { f.cleanup() }
        let store = f.store()
        let initial = try await store.load()
        let corrupt = Data("bad manifest".utf8)
        try write(corrupt, f, "manifest.json")
        await #expect(throws: BuildStoreError.invalidData) { _ = try await store.load() }
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(try await store.restoreBackup().workspace == initial.workspace)
        let retained = try FileManager.default.contentsOfDirectory(at: f.directory, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("preserved-manifest-") }
        #expect(try Data(contentsOf: #require(retained.first)) == corrupt)
    }

    // Verify the scenario: preservation Failure Prevents Backup Restore From Replacing Primary.
    @Test func preservationFailurePreventsBackupRestoreFromReplacingPrimary() async throws {
        // Create isolated workspace files for this scenario; the test owns their cleanup.
        let f = try WorkspaceTestFixture()
        // Run fixture cleanup when this scope exits, including an early exit caused by a thrown error.
        defer { f.cleanup() }
        let io = FaultWorkspaceFiles()
        let store = f.store(files: io)
        _ = try await store.load()
        let original = Data("broken primary".utf8)
        try write(original, f, "workspace.json")
        io.failWrites(to: "preserved-")
        await #expect(throws: BuildStoreError.writeFailed) { _ = try await store.restoreBackup() }
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(try bytes(f, "workspace.json") == original)
    }

    // Verify the scenario: invalid Recovery Structure Cannot Replace Good Recovery.
    @Test func invalidRecoveryStructureCannotReplaceGoodRecovery() async throws {
        // Create isolated workspace files for this scenario; the test owns their cleanup.
        let f = try WorkspaceTestFixture()
        // Run fixture cleanup when this scope exits, including an early exit caused by a thrown error.
        defer { f.cleanup() }
        let store = f.store()
        var archive = WorkspaceRecovery()
        archive.updateCurrent(BuildWorkspace())
        try await store.writeRecovery(archive)
        let good = try bytes(f, "recovery.json")
        archive.drafts.append(try #require(archive.drafts.first))
        await #expect(throws: BuildStoreError.recoveryUnavailable) { try await store.writeRecovery(archive) }
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(try bytes(f, "recovery.json") == good)
    }

    // Verify the scenario: backup Warning For An Older Valid Backup Survives Reload.
    @Test func backupWarningForAnOlderValidBackupSurvivesReload() async throws {
        // Create isolated workspace files for this scenario; the test owns their cleanup.
        let f = try WorkspaceTestFixture()
        // Run fixture cleanup when this scope exits, including an early exit caused by a thrown error.
        defer { f.cleanup() }
        let io = FaultWorkspaceFiles()
        let store = f.store(files: io)
        let initial = try await store.load()
        let first = try await store.save(BuildWorkspace(configuration: BuildConfiguration(cpuID: "7600")), replacing: initial.id)
        io.failWrites(to: "backup.json")
        let latest = try await store.save(BuildWorkspace(configuration: BuildConfiguration(gpuID: "4070s")), replacing: first.id)
        // Record whether the required condition holds; a failed expectation identifies the regression.
        #expect(latest.backupNeedsRepair)
        #expect(try await f.store().load().backupNeedsRepair)
    }

    // Verify the scenario: completed Journal Cannot Resurrect Stale Initial Workspace.
    @Test func completedJournalCannotResurrectStaleInitialWorkspace() async throws {
        // Create isolated workspace files for this scenario; the test owns their cleanup.
        let f = try WorkspaceTestFixture()
        // Run fixture cleanup when this scope exits, including an early exit caused by a thrown error.
        defer { f.cleanup() }
        _ = try await f.store().load()
        for name in ["workspace.json", "backup.json", "manifest.json"] {
            try FileManager.default.removeItem(at: f.directory.appendingPathComponent(name))
        }
        await #expect(throws: BuildStoreError.missingWorkspace) { _ = try await f.store().load() }
    }

    // Verify the scenario: interrupted Journal Finalization Resumes Without Reimporting Defaults.
    @Test func interruptedJournalFinalizationResumesWithoutReimportingDefaults() async throws {
        // Create isolated workspace files for this scenario; the test owns their cleanup.
        let f = try WorkspaceTestFixture()
        // Run fixture cleanup when this scope exits, including an early exit caused by a thrown error.
        defer { f.cleanup() }
        f.defaults.set("7600", forKey: "selectedCPU")
        let io = FaultWorkspaceFiles()
        io.failWrite(to: "migration.json", ordinal: 2)
        await #expect(throws: BuildStoreError.writeFailed) { _ = try await f.store(files: io).load() }
        f.defaults.set("14600k", forKey: "selectedCPU")
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(try await f.store().load().workspace.configuration.cpuID == "7600")
    }

}
