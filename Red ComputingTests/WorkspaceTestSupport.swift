import Foundation
import Testing
@testable import Red_Computing

@MainActor
final class MemoryBuildStore: BuildStoring {
    var workspace = BuildWorkspace()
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

    @MainActor func load() async throws -> WorkspaceCommit {
        if failReads { throw BuildStoreError.readFailed }
        return WorkspaceCommit(workspace: workspace, id: id, backupNeedsRepair: backupNeedsRepair, isNewInstallation: newInstallation)
    }

    @MainActor func save(_ workspace: BuildWorkspace, replacing id: UUID) async throws -> WorkspaceCommit {
        if pauseNextWrite {
            pauseNextWrite = false
            await withCheckedContinuation { suspendedWrite = $0 }
        }
        if failWrites { throw BuildStoreError.writeFailed }
        guard id == self.id else { throw BuildStoreError.changedOnDisk }
        self.workspace = workspace
        self.id = UUID()
        savedWorkspaces.append(workspace)
        return WorkspaceCommit(workspace: workspace, id: self.id, backupNeedsRepair: backupNeedsRepair)
    }

    @MainActor func readRecovery() async throws -> WorkspaceRecovery? { recovery }
    @MainActor func writeRecovery(_ recovery: WorkspaceRecovery) async throws {
        if failRecoveryWrites { throw BuildStoreError.writeFailed }
        self.recovery = recovery
    }
    @MainActor func removeRecovery() async throws {
        if failRecoveryRemoval { throw BuildStoreError.writeFailed }
        recovery = nil
    }
    @MainActor func hasValidBackup() async -> Bool { false }
    @MainActor func restoreBackup() async throws -> WorkspaceCommit { throw BuildStoreError.invalidData }
    @MainActor func repairBackup() async throws {
        if failWrites { throw BuildStoreError.writeFailed }
        backupNeedsRepair = false
    }
}

@MainActor
final class WorkspaceTestFixture {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    let suite = "RedComputing-StorageTests-" + UUID().uuidString
    let defaults: UserDefaults

    init() throws {
        defaults = try #require(UserDefaults(suiteName: suite))
    }

    func store(files: any WorkspaceFileAccess = LocalWorkspaceFiles()) -> BuildStore {
        BuildStore(directory: directory, legacy: LegacyWorkspaceSource(defaults: defaults), files: files)
    }

    func cleanup() {
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: directory)
    }
}

/// Failure switches are synchronized because the disk service runs off-main.
nonisolated final class FaultWorkspaceFiles: WorkspaceFileAccess, @unchecked Sendable {
    private let lock = NSLock()
    private var failingNames: Set<String> = []
    private var failingReads: Set<String> = []
    private var writeCounts: [String: Int] = [:]
    private var failAtCount: [String: Int] = [:]
    private let local = LocalWorkspaceFiles()

    func failWrites(to name: String, enabled: Bool = true) {
        lock.withLock {
            if enabled { failingNames.insert(name) } else { failingNames.remove(name) }
        }
    }

    func failReads(from name: String, enabled: Bool = true) {
        lock.withLock {
            if enabled { failingReads.insert(name) } else { failingReads.remove(name) }
        }
    }

    func failWrite(to name: String, ordinal: Int) {
        lock.withLock { failAtCount[name] = ordinal }
    }

    func read(_ url: URL) throws -> Data? {
        if lock.withLock({ failingReads.contains(url.lastPathComponent) }) { throw BuildStoreError.readFailed }
        return try local.read(url)
    }

    func write(_ data: Data, to url: URL) throws {
        let fail = lock.withLock {
            let name = url.lastPathComponent
            writeCounts[name, default: 0] += 1
            return failingNames.contains(where: { name.hasPrefix($0) }) || failAtCount[name] == writeCounts[name]
        }
        if fail { throw BuildStoreError.writeFailed }
        try local.write(data, to: url)
    }

    func createDirectory(_ url: URL) throws { try local.createDirectory(url) }
    func remove(_ url: URL) throws { try local.remove(url) }
}
