// Keeps the editable draft, saved snapshots, and active saved-build identity in one storage unit.

import Foundation

/// A single persisted snapshot keeps saved builds and the independent working draft consistent.
nonisolated struct BuildWorkspace: Codable, Equatable, Sendable {
    var savedBuilds: [SavedBuild] = []
    var configuration = BuildConfiguration()
    var activeBuildID: UUID?
}
