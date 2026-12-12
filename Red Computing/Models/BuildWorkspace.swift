// Keeps the editable draft, saved snapshots, and active saved-build identity in one storage unit.
// Keep the editable configuration and named builds in one persisted value.
// An active build ID links the editor to a saved entry; it is not a second configuration store.

import Foundation

/// A single persisted snapshot keeps saved builds and the independent working draft consistent.
nonisolated struct BuildWorkspace: Codable, Equatable, Sendable {
    // Named configuration snapshots retained in this workspace.
    var savedBuilds: [SavedBuild] = []
    // Current configuration value used by this part of the build workflow.
    var configuration = BuildConfiguration()
    // Optional link to the named build currently represented by the editor.
    var activeBuildID: UUID?
}
