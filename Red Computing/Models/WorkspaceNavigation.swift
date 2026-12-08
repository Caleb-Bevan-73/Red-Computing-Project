// Defines tab, guide, and editor-section destinations independently of their SwiftUI presentation.

import Foundation

nonisolated enum WorkspaceTab: String, Hashable {
    case builds, compare, learn
}

/// IDs identify destinations; routes never own a second mutable build or article.
nonisolated struct GuideDestination: Hashable {
    let id: String

    static let gpuLearning = Self(id: "gpu-learning")
    static let gpuCatalog = Self(id: "gpu-catalog")
}

nonisolated enum BuildSection: String, CaseIterable, Identifiable {
    case savedBuilds, components, compatibility, resources

    var id: Self { self }

    var title: String {
        switch self {
        case .savedBuilds: String(localized: "Saved Builds")
        case .components: String(localized: "Components")
        case .compatibility: String(localized: "Compatibility")
        case .resources: String(localized: "Resources")
        }
    }

    var symbol: String {
        switch self {
        case .savedBuilds: "folder"
        case .components: "cpu"
        case .compatibility: "checklist"
        case .resources: "books.vertical"
        }
    }
}
