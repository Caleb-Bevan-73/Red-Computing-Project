// Stores an independently named configuration snapshot with a stable identity.

import Foundation

nonisolated struct SavedBuild: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    var name: String
    var configuration: BuildConfiguration
}
