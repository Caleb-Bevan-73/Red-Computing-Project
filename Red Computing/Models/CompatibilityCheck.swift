// Describes one compatibility finding, including uncertainty and the component categories it affects.

import Foundation

import Foundation

enum CompatibilityStatus: String {
    case incompatible = "Incompatible"
    case conditional = "Conditional"
    case unknown = "Unknown"
    case compatible = "Compatible"

    var localizedTitle: String {
        switch self {
        case .incompatible: String(localized: "Incompatible")
        case .conditional: String(localized: "Conditional")
        case .unknown: String(localized: "Unknown")
        case .compatible: String(localized: "Compatible")
        }
    }
}

struct CompatibilityCheck: Identifiable {
    let id: String
    let kinds: Set<PartKind>
    let status: CompatibilityStatus
    let message: String
}
