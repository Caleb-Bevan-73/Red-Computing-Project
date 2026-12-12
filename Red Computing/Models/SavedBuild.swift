// Stores an independently named configuration snapshot with a stable identity.
// Pair a saved build's identity and name with its component configuration.
// Renaming a saved build does not require replacing its identity or its selections.

import Foundation

nonisolated struct SavedBuild: Identifiable, Codable, Equatable, Sendable {
    // Identifies this value within its owning collection or stored snapshot.
    let id: UUID
    // Readable name kept separately from the identifier used to resolve this record.
    var name: String
    // Current configuration value used by this part of the build workflow.
    var configuration: BuildConfiguration
}
