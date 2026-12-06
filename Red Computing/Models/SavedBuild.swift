import Foundation

nonisolated struct SavedBuild: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    var name: String
    var configuration: BuildConfiguration
}
