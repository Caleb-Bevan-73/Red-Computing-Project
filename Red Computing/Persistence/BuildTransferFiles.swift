// Coordinates bounded imports and temporary export files for the system sharing interfaces.
// Read security-scoped imports and prepare temporary editable-build attachments.
// The codec validates document contents; this service handles file access and attachment lifetime concerns.

import Foundation
import CoreTransferable
import UniformTypeIdentifiers

extension UTType {
    nonisolated static let redBuild = UTType(exportedAs: PortableBuild.format, conformingTo: .json)
}

nonisolated struct BuildTransferAttachment: Transferable, Sendable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .redBuild) { item in
            SentTransferredFile(item.url, allowAccessingOriginalFile: false)
        }
    }
}

/// File coordination, bounded reads and export staging never run on MainActor.
actor BuildTransferFiles {
    static let shared = BuildTransferFiles()

    // Access the incoming file's permitted scope, enforce size limits, and return validated portable build
    // data.
    func read(_ url: URL) throws -> PortableBuild {
        guard url.isFileURL else { throw BuildTransferError.unavailable }
        // Balance access only if the URL granted a security scope. An app-owned local
        // file can be readable without obtaining a scope, so false alone is not a read failure.
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        var result: Result<Data, any Error> = .failure(BuildTransferError.unavailable)
        var coordinationError: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { coordinated in
            result = Result {
                guard try coordinated.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
                    throw BuildTransferError.unavailable
                }
                let handle = try FileHandle(forReadingFrom: coordinated)
                defer { try? handle.close() }
                // Read one extra byte to detect oversized files without loading the entire file into memory.
                let data = try handle.read(upToCount: TransferJSONGuard.maximumBytes + 1) ?? Data()
                guard data.count <= TransferJSONGuard.maximumBytes else { throw BuildTransferError.limit }
                return data
            }
        }
        if coordinationError != nil { throw BuildTransferError.unavailable }
        return try BuildTransferCodec.decode(result.get())
    }

    // Encode the frozen configuration into a temporary editable-build attachment for an explicit share
    // action.
    func prepare(configuration: BuildConfiguration, title: String, sourceVersion: String, date: Date,
                 names: [String: String]) throws -> BuildTransferAttachment {
        let data = try BuildTransferCodec.data(configuration: configuration, title: title,
                                               sourceVersion: sourceVersion, date: date, names: names)
        // Unique exports are immutable. Retain for seven days, including after a
        // preview closes, so asynchronous destinations can finish reading.
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("RedBuildExports", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let old = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: [.contentModificationDateKey])
        for url in old {
            if let modified = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
               modified < Date.now.addingTimeInterval(-7 * 86_400) { try? FileManager.default.removeItem(at: url) }
        }
        let folder = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let filename = Self.filename(title)
        let url = folder.appendingPathComponent(filename).appendingPathExtension("redbuild")
        try data.write(to: url, options: .atomic)
        return BuildTransferAttachment(url: url)
    }

    // Create a usable attachment filename from the export title without making the title a directory path.
    nonisolated static func filename(_ title: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_ "))
        // The display title is not a path. Restrict the filename to a small character
        // set and length, while the unique parent directory prevents export-name collisions.
        let safe = String(title.unicodeScalars.filter { allowed.contains($0) }.prefix(60))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return safe.isEmpty ? "Red Computing Build" : safe
    }
}
