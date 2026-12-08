// Creates live or explicitly isolated test storage without redirecting the user's normal workspace.

import Foundation

/// App composition is separate from storage transactions. Keep conditional
/// UI-test construction with its debug-only implementation in this file.
extension BuildStore {
    @MainActor
    static func live() -> BuildStore {
        let support = URL.applicationSupportDirectory.appendingPathComponent("RedComputing", isDirectory: true)
        #if DEBUG
        let environment = ProcessInfo.processInfo.environment
        // Accept only an explicit UUID namespace for debug fixtures. This keeps test
        // paths distinct and prevents arbitrary environment text from becoming a storage path.
        if let namespace = environment["RED_COMPUTING_TEST_WORKSPACE"], let id = UUID(uuidString: namespace) {
            return BuildStore(directory: support.appendingPathComponent("UITests/" + id.uuidString, isDirectory: true),
                              files: WorkspaceUITestFiles(fixture: environment["RED_COMPUTING_STORAGE_FIXTURE"] ?? ""))
        }
        #endif
        return BuildStore(directory: support.appendingPathComponent("Workspace", isDirectory: true),
                          legacy: LegacyWorkspaceSource(defaults: .standard))
    }
}

#if DEBUG

/// Debug-only failure injection, used exclusively with an explicit UUID-namespaced
/// UI-test directory. It cannot redirect or reset the user's normal workspace.
nonisolated struct WorkspaceUITestFiles: WorkspaceFileAccess {
    let fixture: String
    private let local = LocalWorkspaceFiles()

    func read(_ url: URL) throws -> Data? {
        if url.lastPathComponent == "workspace.json" {
            if fixture == "unreadable" { return Data("isolated malformed workspace".utf8) }
            if fixture == "future" { return Data(#"{"version":999}"#.utf8) }
        }
        return try local.read(url)
    }

    func write(_ data: Data, to url: URL) throws {
        if fixture == "writeFailureOnce" && url.lastPathComponent == "workspace.json" {
            let marker = url.deletingLastPathComponent().appendingPathComponent("injected-write-failure")
            // Persist consumption of the one-shot failure outside workspace.json. A newly
            // created store or relaunched test app must not inject the same first-write failure again.
            if try local.read(marker) == nil {
                try local.write(Data("consumed".utf8), to: marker)
                throw BuildStoreError.writeFailed
            }
        }
        if fixture == "writeFailure" && url.lastPathComponent == "workspace.json" {
            throw BuildStoreError.writeFailed
        }
        if fixture == "backupFailure" && url.lastPathComponent == "backup.json" {
            throw BuildStoreError.writeFailed
        }
        try local.write(data, to: url)
    }

    func createDirectory(_ url: URL) throws { try local.createDirectory(url) }
    func remove(_ url: URL) throws { try local.remove(url) }
}
#endif
