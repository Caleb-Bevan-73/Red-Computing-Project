// Serializes workspace transactions and protects prior data during migration, conflict, and recovery.

import Foundation

nonisolated protocol BuildStoring: Sendable {
    func load() async throws -> WorkspaceCommit
    /// Requires the commit identity from a successful load/save. Callers submit a whole
    /// workspace and receive the new identity rather than mutating storage state directly.
    func save(_ workspace: BuildWorkspace, replacing id: UUID) async throws -> WorkspaceCommit
    func readRecovery() async throws -> WorkspaceRecovery?
    func writeRecovery(_ recovery: WorkspaceRecovery) async throws
    func removeRecovery() async throws
    func hasValidBackup() async -> Bool
    func restoreBackup() async throws -> WorkspaceCommit
    func repairBackup() async throws
}

nonisolated enum BuildStoreError: LocalizedError, Equatable {
    case invalidData
    case unsupportedVersion(Int)
    case missingWorkspace
    case readFailed
    case writeFailed
    case changedOnDisk
    case recoveryUnavailable

    var errorDescription: String? {
        switch self {
        case .invalidData: "The stored data is malformed. The original has been left untouched."
        case .unsupportedVersion: "This data uses a storage version this app cannot open. Update the app; the original has been left untouched."
        case .missingWorkspace: "Previously established workspace storage is missing. Legacy data will not be imported again."
        case .readFailed: "The local file could not be read. Try again when storage is available."
        case .writeFailed: "The local file could not be written. Check available device storage and try again."
        case .changedOnDisk: "The workspace changed outside this editor. Reload it before saving; your current work has been kept."
        case .recoveryUnavailable: "Recovery data could not be opened. It has been left untouched."
        }
    }
}

/// Captured on the main actor; UserDefaults never crosses into the storage actor.
nonisolated struct LegacyWorkspaceSource: Sendable {
    var data: Data?
    var invalidPayload = false
    var hasExistingData = false
    var cpuID = ""
    var gpuID = ""

    @MainActor
    init(defaults: UserDefaults) {
        let value = defaults.object(forKey: "buildWorkspace.v1")
        data = value as? Data
        let legacyCPU = defaults.object(forKey: "selectedCPU")
        let legacyGPU = defaults.object(forKey: "selectedGPU")
        hasExistingData = value != nil || legacyCPU != nil || legacyGPU != nil
        invalidPayload = (value != nil && data == nil)
            || (value == nil && ((legacyCPU != nil && !(legacyCPU is String)) || (legacyGPU != nil && !(legacyGPU is String))))
        cpuID = defaults.string(forKey: "selectedCPU") ?? ""
        gpuID = defaults.string(forKey: "selectedGPU") ?? ""
    }

    init(data: Data? = nil, invalidPayload: Bool = false, cpuID: String = "", gpuID: String = "") {
        self.hasExistingData = data != nil || invalidPayload || !cpuID.isEmpty || !gpuID.isEmpty
        self.data = data
        self.invalidPayload = invalidPayload
        self.cpuID = cpuID
        self.gpuID = gpuID
    }

    func workspace() throws -> BuildWorkspace {
        guard !invalidPayload else { throw BuildStoreError.invalidData }
        if let data {
            do { return try JSONDecoder().decode(BuildWorkspace.self, from: data) }
            catch { throw BuildStoreError.invalidData }
        }
        return BuildWorkspace(configuration: BuildConfiguration(cpuID: cpuID, gpuID: gpuID))
    }
}

/// Injectable synchronous operations run only within the storage actor's
/// non-suspending transactions. This allows precise disk-failure tests.
nonisolated protocol WorkspaceFileAccess: Sendable {
    func read(_ url: URL) throws -> Data?
    func write(_ data: Data, to url: URL) throws
    func createDirectory(_ url: URL) throws
    func remove(_ url: URL) throws
}

nonisolated struct LocalWorkspaceFiles: WorkspaceFileAccess {
    func read(_ url: URL) throws -> Data? {
        do { return try Data(contentsOf: url) }
        catch let error as CocoaError where error.code == .fileReadNoSuchFile { return nil }
    }

    func write(_ data: Data, to url: URL) throws {
        try data.write(to: url, options: .atomic)
    }

    func createDirectory(_ url: URL) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    func remove(_ url: URL) throws {
        do { try FileManager.default.removeItem(at: url) }
        catch let error as CocoaError where error.code == .fileNoSuchFile { }
    }
}

/// All I/O and complete transactions are serialized here, without suspension
/// inside a transaction. Atomic replacement is not a device-loss guarantee.
actor BuildStore: BuildStoring {
    private struct Header: Decodable { let version: Int }
    private struct Envelope: Codable {
        var version = 2
        let id: UUID
        var previousID: UUID?
        let workspace: BuildWorkspace
    }
    private struct Manifest: Codable {
        var version = 2
        var ready: Bool
    }

    let directory: URL
    private let legacy: LegacyWorkspaceSource
    private let files: any WorkspaceFileAccess
    private var loadedID: UUID?

    init(directory: URL, legacy: LegacyWorkspaceSource = LegacyWorkspaceSource(),
         files: any WorkspaceFileAccess = LocalWorkspaceFiles()) {
        self.directory = directory
        self.legacy = legacy
        self.files = files
    }

    private func url(_ name: String) -> URL { directory.appendingPathComponent(name) }

    private func read(_ name: String) throws -> Data? {
        do { return try files.read(url(name)) }
        catch { throw BuildStoreError.readFailed }
    }

    private func write(_ data: Data, _ name: String) throws {
        do {
            try files.createDirectory(directory)
            try files.write(data, to: url(name))
        } catch { throw BuildStoreError.writeFailed }
    }

    private func validate(_ workspace: BuildWorkspace) throws {
        guard Set(workspace.savedBuilds.map(\.id)).count == workspace.savedBuilds.count,
              workspace.savedBuilds.allSatisfy({ !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }),
              workspace.activeBuildID == nil || workspace.savedBuilds.contains(where: { $0.id == workspace.activeBuildID })
        else { throw BuildStoreError.invalidData }
        for configuration in [workspace.configuration] + workspace.savedBuilds.map(\.configuration) {
            if let retention = configuration.transferRetention {
                do { try BuildTransferCodec.validateRetention(retention) }
                catch { throw BuildStoreError.invalidData }
            }
        }
    }

    private func checkVersion(_ data: Data) throws {
        let header: Header
        do { header = try JSONDecoder().decode(Header.self, from: data) }
        catch { throw BuildStoreError.invalidData }
        guard (1...2).contains(header.version) else { throw BuildStoreError.unsupportedVersion(header.version) }
    }

    private func decode(_ data: Data) throws -> Envelope {
        try checkVersion(data)
        let envelope: Envelope
        do { envelope = try JSONDecoder().decode(Envelope.self, from: data) }
        catch { throw BuildStoreError.invalidData }
        try validate(envelope.workspace)
        return envelope
    }

    private func encode(_ workspace: BuildWorkspace, previousID: UUID? = nil) throws -> Data {
        try validate(workspace)
        do { return try JSONEncoder().encode(Envelope(id: UUID(), previousID: previousID, workspace: workspace)) }
        catch { throw BuildStoreError.invalidData }
    }

    private func result(_ data: Data, backupNeedsRepair: Bool = false) throws -> WorkspaceCommit {
        let envelope = try decode(data)
        loadedID = envelope.id
        return WorkspaceCommit(workspace: envelope.workspace, id: envelope.id, backupNeedsRepair: backupNeedsRepair)
    }

    func load() throws -> WorkspaceCommit {
        // Forget the previous load's write permission before inspecting disk.
        // If this load fails, callers must not continue saving with an obsolete token.
        loadedID = nil
        let manifestData = try read("manifest.json")
        var manifest: Manifest?
        if let manifestData {
            try checkVersion(manifestData)
            do { manifest = try JSONDecoder().decode(Manifest.self, from: manifestData) }
            catch { throw BuildStoreError.invalidData }
        }
        if let primary = try read("workspace.json") {
            _ = try decode(primary) // Future schema: stop before any maintenance.
            if manifest?.ready != true {
                try write(JSONEncoder().encode(Manifest(ready: true)), "manifest.json")
            }
            try markMigrationComplete()
            return try result(primary, backupNeedsRepair: !backupMatches(primary))
        }
        guard manifest?.ready != true else { throw BuildStoreError.missingWorkspace }

        // A bootstrap is an exact migration journal, never a fallback after an
        // established workspace disappears. Legacy defaults are read only once.
        let bootstrap: Data
        var isNewInstallation = false
        if let pending = try read("migration.json") {
            try checkVersion(pending)
            if let marker = try? JSONDecoder().decode(Manifest.self, from: pending), marker.ready {
                throw BuildStoreError.missingWorkspace
            }
            _ = try decode(pending)
            // Resume the same interrupted migration bytes, including their commit ID.
            // Re-reading legacy defaults here could import a different or stale workspace.
            bootstrap = pending
        } else {
            guard try read("backup.json") == nil, manifest == nil else { throw BuildStoreError.missingWorkspace }
            isNewInstallation = !legacy.hasExistingData
            bootstrap = try encode(legacy.workspace())
            try write(bootstrap, "migration.json")
        }
        // This marker separates an incomplete first setup from an established
        // workspace whose primary file later disappears; only the former may finish bootstrap.
        try write(JSONEncoder().encode(Manifest(ready: false)), "manifest.json")
        try write(bootstrap, "workspace.json")
        // No editor may save until initialization is durably marked complete.
        try write(JSONEncoder().encode(Manifest(ready: true)), "manifest.json")
        try markMigrationComplete()
        var warning = false
        do { try refreshBackup(bootstrap) } catch { warning = true }
        var loaded = try result(bootstrap, backupNeedsRepair: warning)
        loaded.isNewInstallation = isNewInstallation
        return loaded
    }

    /// After initialization, the journal becomes a tombstone rather than a stale
    /// workspace fallback, even if the main manifest later disappears.
    private func markMigrationComplete() throws {
        guard let journal = try read("migration.json") else { return }
        try checkVersion(journal)
        if let marker = try? JSONDecoder().decode(Manifest.self, from: journal), marker.ready { return }
        _ = try decode(journal)
        try write(JSONEncoder().encode(Manifest(ready: true)), "migration.json")
    }

    /// Requires the caller's last commit ID to still match disk before replacing the primary file.
    func save(_ workspace: BuildWorkspace, replacing id: UUID) throws -> WorkspaceCommit {
        guard loadedID == id, let prior = try read("workspace.json") else { throw BuildStoreError.changedOnDisk }
        let previous = try decode(prior)
        // The actor's remembered token is not enough: another store instance may
        // have written since load. Compare the on-disk token too before this replacement.
        guard previous.id == id else { throw BuildStoreError.changedOnDisk }
        let next = try encode(workspace, previousID: id)
        try write(next, "workspace.json") // Commit point: later backup failure is a warning.
        var warning = false
        // Rotate the previous validated primary into backup only after the new
        // primary commits. Backup failure must not turn an already completed save into a retry.
        do { try refreshBackup(prior) } catch { warning = true }
        return try result(next, backupNeedsRepair: warning)
    }

    func hasValidBackup() -> Bool {
        guard let data = try? read("backup.json"), (try? decode(data)) != nil else { return false }
        return true
    }

    /// Preserves original bytes before explicit restoration and refuses to downgrade future schemas.
    func restoreBackup() throws -> WorkspaceCommit {
        // Never downgrade a newer primary or storage manifest, even explicitly.
        guard let backup = try read("backup.json") else { throw BuildStoreError.missingWorkspace }
        let restored = try decode(backup)
        if let manifest = try read("manifest.json") {
            do {
                try checkVersion(manifest)
                _ = try JSONDecoder().decode(Manifest.self, from: manifest)
            } catch BuildStoreError.unsupportedVersion(let version) {
                throw BuildStoreError.unsupportedVersion(version)
            } catch {
                try write(manifest, "preserved-manifest-\(UUID().uuidString).json")
            }
        }
        if let original = try read("workspace.json") {
            do { _ = try decode(original) }
            catch BuildStoreError.unsupportedVersion(let version) { throw BuildStoreError.unsupportedVersion(version) }
            catch { } // Corrupt raw bytes are preserved before replacement.
            try write(original, "preserved-\(UUID().uuidString).json")
        }
        if let journal = try read("migration.json") {
            do {
                try checkVersion(journal)
                if (try? JSONDecoder().decode(Manifest.self, from: journal))?.ready != true { _ = try decode(journal) }
            }
            catch BuildStoreError.unsupportedVersion(let version) { throw BuildStoreError.unsupportedVersion(version) }
            catch { try write(journal, "preserved-migration-\(UUID().uuidString).json") }
        }
        // Restoration creates a new commit identity rather than reviving the old one.
        // Editors holding a pre-restore token will have to reload before writing again.
        let data = try encode(restored.workspace, previousID: restored.id)
        try write(JSONEncoder().encode(Manifest(ready: true)), "migration.json")
        // Mark initialization before replacement; missing primary remains blocked if interrupted.
        try write(JSONEncoder().encode(Manifest(ready: true)), "manifest.json")
        try write(data, "workspace.json")
        return try result(data)
    }

    func repairBackup() throws {
        guard let data = try read("workspace.json") else { throw BuildStoreError.missingWorkspace }
        _ = try decode(data)
        try refreshBackup(data)
    }

    /// Accepts either the current snapshot or its immediate predecessor as a healthy backup.
    private func backupMatches(_ primary: Data) -> Bool {
        guard let current = try? decode(primary), let backup = try? read("backup.json"),
              let prior = try? decode(backup) else { return false }
        return prior.id == current.id || prior.id == current.previousID
    }

    private func refreshBackup(_ data: Data) throws {
        _ = try decode(data)
        if let original = try read("backup.json") {
            do { _ = try decode(original) }
            catch BuildStoreError.unsupportedVersion(let version) {
                throw BuildStoreError.unsupportedVersion(version)
            } catch {
                // Retain damaged backup bytes before rotating validated data into place.
                try write(original, "preserved-backup-\(UUID().uuidString).json")
            }
        }
        try write(data, "backup.json")
    }

    func readRecovery() throws -> WorkspaceRecovery? {
        guard let data = try read("recovery.json") else { return nil }
        try checkVersion(data)
        let recovery: WorkspaceRecovery
        do { recovery = try JSONDecoder().decode(WorkspaceRecovery.self, from: data) }
        catch { throw BuildStoreError.recoveryUnavailable }
        try validateRecovery(recovery)
        return recovery
    }

    func writeRecovery(_ recovery: WorkspaceRecovery) throws {
        // Refuse to overwrite unknown or damaged recovery data as well.
        _ = try readRecovery()
        try validateRecovery(recovery)
        var upgraded = recovery
        upgraded.version = 2
        try write(JSONEncoder().encode(upgraded), "recovery.json")
    }

    private func validateRecovery(_ recovery: WorkspaceRecovery) throws {
        guard (1...2).contains(recovery.version), !recovery.drafts.isEmpty,
              Set(recovery.drafts.map(\.id)).count == recovery.drafts.count,
              recovery.activeID == nil || recovery.drafts.contains(where: { $0.id == recovery.activeID }),
              recovery.needsChoice || recovery.activeID != nil,
              recovery.drafts.allSatisfy({ !$0.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
        else { throw BuildStoreError.recoveryUnavailable }
        for draft in recovery.drafts { try validate(draft.workspace) }
    }

    func removeRecovery() throws {
        _ = try readRecovery()
        do { try files.remove(url("recovery.json")) }
        catch { throw BuildStoreError.writeFailed }
    }
}
