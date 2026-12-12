// Defines the portable build format and inert metadata retained for future re-export.
// Represent the public build-transfer format and optional metadata it preserves.
// A foreign namespace stays distinct from a locally recognized catalog reference.

import Foundation

nonisolated enum BuildTransferError: LocalizedError {
    case malformed, limit, unsupported, duplicate, empty, busy, unavailable

    var errorDescription: String? {
        switch self {
        case .malformed: String(localized: "This build file is malformed or contains invalid identifiers. Nothing was imported.")
        case .limit: String(localized: "This build file exceeds the supported size or complexity limits.")
        case .unsupported: String(localized: "This build requires a newer format or unsupported selection rules. Update the app before importing it.")
        case .duplicate: String(localized: "This file repeats a category or requests multiple components in one slot. Nothing was imported.")
        case .empty: String(localized: "Choose a component before sharing. Empty build templates are not supported.")
        case .busy: String(localized: "Finish or cancel the current task before opening another build file.")
        case .unavailable: String(localized: "The build file could not be read. Select it again to retry.")
        }
    }
}

nonisolated struct PortableComponent: Codable, Equatable, Sendable, Identifiable {
    var fields: [String: TransferJSON]
    // Category used to group this record and apply the appropriate presentation or matching rules.
    var category: String { fields["category"]?.string ?? "" }
    // Identifies this value within its owning collection or stored snapshot.
    var id: String { category }
    var product: [String: TransferJSON]? { fields["product"]?.object }
    var namespace: String? { product?["namespace"]?.string }
    var productID: String? { product?["id"]?.string }
    var hint: String? { fields["nameHint"]?.string }
    // Presence means the file carries a product reference, not that it is
    // available or trusted. The codec validates its shape before import.
    var hasSelection: Bool { product != nil }
}

/// Only transport provenance/extensions live here, never another editable build.
nonisolated struct TransferRetention: Codable, Equatable, Sendable {
    // Optional root-level JSON fields retained without allowing them to replace known format controls.
    var rootFields: [String: TransferJSON] = [:]
    // Ordered transferred component entries, including supported opaque optional data.
    var entries: [PortableComponent] = []
}

nonisolated struct PortableBuild: Equatable, Sendable {
    static let format = "com.red-apps.red-computing.build"
    static let catalogNamespace = "com.red-apps.red-computing.catalog"
    let suggestedName: String
    // Originating app version carried with a transferred or shared build.
    let sourceVersion: String
    let exportedAt: String
    let retention: TransferRetention
}

extension PartKind {
    /// Stable wire identifiers are independent of user-visible/raw labels.
    nonisolated var transferID: String {
        switch self {
        case .cpu: "cpu"
        case .gpu: "gpu"
        case .motherboard: "motherboard"
        case .ram: "memory"
        case .storage: "storage"
        case .psu: "power-supply"
        }
    }

    // Resolve a supported wire-format category to the local enum without interpreting arbitrary unfamiliar
    // categories.
    nonisolated static func transferKind(_ id: String) -> PartKind? {
        allCases.first { $0.transferID == id }
    }
}
