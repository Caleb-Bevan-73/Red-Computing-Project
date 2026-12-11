// Defines tab, guide, and editor-section destinations independently of their SwiftUI presentation.

import Foundation

nonisolated enum WorkspaceTab: String, Hashable {
    case builds, compare, learn
}

/// IDs identify destinations; routes never own a second mutable build or article.
nonisolated struct GuideDestination: Hashable, Identifiable {
    let id: String

    static let gpuLearning = Self(id: "gpu-learning")
    static let gpuCatalog = Self(id: "gpu-catalog")
    static let cpuCatalog = Self(id: "cpu-catalog")

    // Carry only stable identity and display scope in the route. CPU data validation
    // rejects slashes in these IDs, preserving the four-field encoding.
    static func cpuRecord(_ cpuID: String, studyID: String, includeEstimates: Bool) -> Self {
        Self(id: "cpu-record/" + cpuID + "/" + studyID + "/" + (includeEstimates ? "all" : "measured"))
    }

    var cpuReference: CPURecordReference? {
        // Preserve empty fields so a malformed route cannot slide later components into
        // an earlier slot. Only the complete four-field format below resolves to a CPU reference.
        let fields = id.split(separator: "/", omittingEmptySubsequences: false)
        guard fields.count == 4, fields[0] == "cpu-record", !fields[1].isEmpty, !fields[2].isEmpty,
              fields[3] == "all" || fields[3] == "measured" else { return nil }
        return CPURecordReference(cpuID: String(fields[1]), studyID: String(fields[2]), includeEstimates: fields[3] == "all")
    }
}

nonisolated struct CPURecordReference: Hashable {
    let cpuID: String
    let studyID: String
    let includeEstimates: Bool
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
