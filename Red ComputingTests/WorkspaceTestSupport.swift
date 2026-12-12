// Provides isolated storage and controllable failures for deterministic workspace tests.
// Provide isolated in-memory and on-disk workspace dependencies for focused tests.
// Failure switches and suspended writes let cases reproduce errors without changing user data.

import Foundation
import Testing
@testable import Red_Computing

@MainActor
final class MemoryBuildStore: BuildStoring {
    var workspace = BuildWorkspace()
    // Identifies this value within its owning collection or stored snapshot.
    // Give this fixture a fresh identity instead of depending on an existing persisted record.
    var id = UUID()
    var recovery: WorkspaceRecovery?
    var newInstallation = false
    var failReads = false
    var failWrites = false
    var failRecoveryWrites = false
    var failRecoveryRemoval = false
    var backupNeedsRepair = false
    var savedWorkspaces: [BuildWorkspace] = []
    var suspendedWrite: CheckedContinuation<Void, Never>?
    var pauseNextWrite = false

    // Return the in-memory fixture’s commit state, or its deliberately injected read failure.
    @MainActor func load() async throws -> WorkspaceCommit {
        if failReads { throw BuildStoreError.readFailed }
        return WorkspaceCommit(workspace: workspace, id: id, backupNeedsRepair: backupNeedsRepair, isNewInstallation: newInstallation)
    }

    // Emulate commit-token replacement and configurable suspension/failure so queued workspace behavior can
    // be tested deterministically.
    @MainActor func save(_ workspace: BuildWorkspace, replacing id: UUID) async throws -> WorkspaceCommit {
        if pauseNextWrite {
            pauseNextWrite = false
            // Tests resume this write explicitly to reproduce edits made while persistence is suspended.
            await withCheckedContinuation { suspendedWrite = $0 }
        }
        if failWrites { throw BuildStoreError.writeFailed }
        // Keep the fake's conflict contract consistent with disk storage. Even a
        // memory-only test must not accept a save carrying an obsolete commit identity.
        guard id == self.id else { throw BuildStoreError.changedOnDisk }
        self.workspace = workspace
        self.id = UUID()
        savedWorkspaces.append(workspace)
        return WorkspaceCommit(workspace: workspace, id: self.id, backupNeedsRepair: backupNeedsRepair)
    }

    // Return this fixture’s separate recovery state without accessing a user workspace.
    @MainActor func readRecovery() async throws -> WorkspaceRecovery? { recovery }
    // Store the recovery value in the fake unless this scenario intentionally injects a write failure.
    @MainActor func writeRecovery(_ recovery: WorkspaceRecovery) async throws {
        if failRecoveryWrites { throw BuildStoreError.writeFailed }
        self.recovery = recovery
    }
    // Remove the fake recovery value only when its injected-removal failure switch permits it.
    @MainActor func removeRecovery() async throws {
        if failRecoveryRemoval { throw BuildStoreError.writeFailed }
        recovery = nil
    }
    // This memory fake intentionally offers no backup; disk-backed fixture tests cover actual backup
    // behavior.
    @MainActor func hasValidBackup() async -> Bool { false }
    // This memory fake rejects restoration rather than inventing a backup it does not hold.
    @MainActor func restoreBackup() async throws -> WorkspaceCommit { throw BuildStoreError.invalidData }
    // Clear the fake’s backup warning only when the injected write-failure state permits success.
    @MainActor func repairBackup() async throws {
        if failWrites { throw BuildStoreError.writeFailed }
        backupNeedsRepair = false
    }
}

@MainActor
final class WorkspaceTestFixture {
    // Each fixture owns its directory and defaults suite. Parallel tests can mutate
    // storage without sharing migration markers, backups, or the developer's workspace.
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    // Give this fixture a fresh identity instead of depending on an existing persisted record.
    let suite = "RedComputing-StorageTests-" + UUID().uuidString
    let defaults: UserDefaults

    init() throws {
        defaults = try #require(UserDefaults(suiteName: suite))
    }

    // Construct the production disk store against this fixture’s private directory, defaults suite, and
    // supplied file adapter.
    func store(files: any WorkspaceFileAccess = LocalWorkspaceFiles()) -> BuildStore {
        BuildStore(directory: directory, legacy: LegacyWorkspaceSource(defaults: defaults), files: files)
    }

    // Remove only this fixture’s defaults domain and temporary directory after the case finishes.
    func cleanup() {
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: directory)
    }
}

/// Failure switches are synchronized because the disk service runs off-main.
nonisolated final class FaultWorkspaceFiles: WorkspaceFileAccess, @unchecked Sendable {
    // The unchecked Sendable conformance relies on this lock for every mutable
    // failure switch/counter. Actual file operations run after releasing the control-state lock.
    private let lock = NSLock()
    private var failingNames: Set<String> = []
    private var failingReads: Set<String> = []
    private var writeCounts: [String: Int] = [:]
    private var failAtCount: [String: Int] = [:]
    private let local = LocalWorkspaceFiles()

    // Update the selected write-failure switch under the shared lock used by the off-main file service.
    func failWrites(to name: String, enabled: Bool = true) {
        lock.withLock {
            if enabled { failingNames.insert(name) } else { failingNames.remove(name) }
        }
    }

    // Update the selected read-failure switch under the same lock as the reader’s checks.
    func failReads(from name: String, enabled: Bool = true) {
        lock.withLock {
            if enabled { failingReads.insert(name) } else { failingReads.remove(name) }
        }
    }

    // Schedule failure for an exact attempted write ordinal, allowing tests to target a specific
    // transaction stage.
    func failWrite(to name: String, ordinal: Int) {
        lock.withLock { failAtCount[name] = ordinal }
    }

    // Inject the configured read failure, otherwise delegate to the real local-file adapter.
    func read(_ url: URL) throws -> Data? {
        if lock.withLock({ failingReads.contains(url.lastPathComponent) }) { throw BuildStoreError.readFailed }
        return try local.read(url)
    }

    // Count and check the attempted write under the lock, then perform permitted file I/O after leaving the
    // control-state lock.
    func write(_ data: Data, to url: URL) throws {
        let fail = lock.withLock {
            let name = url.lastPathComponent
            // Count attempted writes, including injected failures, so an ordinal can target
            // a precise transaction stage such as recovery bookkeeping after a successful primary save.
            writeCounts[name, default: 0] += 1
            return failingNames.contains(where: { name.hasPrefix($0) }) || failAtCount[name] == writeCounts[name]
        }
        if fail { throw BuildStoreError.writeFailed }
        try local.write(data, to: url)
    }

    // Delegate directory creation to the real local implementation inside the isolated fixture.
    func createDirectory(_ url: URL) throws { try local.createDirectory(url) }
    // Delegate removal to the real local implementation inside the isolated fixture.
    func remove(_ url: URL) throws { try local.remove(url) }
}
