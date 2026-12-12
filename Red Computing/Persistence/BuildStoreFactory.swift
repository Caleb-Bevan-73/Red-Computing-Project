// Creates live or explicitly isolated test storage without redirecting the user's normal workspace.
// Choose the workspace directory and file-access implementation at the composition boundary.
// Isolated test workspaces use their own paths and failure fixtures, not the user's normal files.

import Foundation

/// App composition is separate from storage transactions. Keep conditional
/// UI-test construction with its debug-only implementation in this file.
extension BuildStore {
    // Create the store at the app's composition boundary, using an isolated namespace only for explicit
    // test runs.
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

    // Delegate ordinary file reads except where the selected UI-test fixture intentionally models an error.
    func read(_ url: URL) throws -> Data? {
        if url.lastPathComponent == "workspace.json" {
            if fixture == "unreadable" { return Data("isolated malformed workspace".utf8) }
            if fixture == "future" { return Data(#"{"version":999}"#.utf8) }
        }
        return try local.read(url)
    }

    // Delegate ordinary writes except where the selected fixture deliberately simulates a storage failure.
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

    // Forward directory creation to the real local-file implementation used by this adapter.
    func createDirectory(_ url: URL) throws { try local.createDirectory(url) }
    // Forward removal through the same local-file implementation rather than bypassing the injected
    // adapter.
    func remove(_ url: URL) throws { try local.remove(url) }
}
#endif
