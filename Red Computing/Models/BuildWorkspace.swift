import Foundation

/// A single persisted snapshot keeps saved builds and the independent working draft consistent.
nonisolated struct BuildWorkspace: Codable, Equatable, Sendable {
    var savedBuilds: [SavedBuild] = []
    var configuration = BuildConfiguration()
    var activeBuildID: UUID?
}
