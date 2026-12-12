// Describes one compatibility finding, including uncertainty and the component categories it affects.
// Describe one finding with its severity, message, and affected component categories.
// The UI can group or highlight findings without recomputing domain rules.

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
    // Identifies this value within its owning collection or stored snapshot.
    let id: String
    // Component categories affected by this compatibility finding.
    let kinds: Set<PartKind>
    // Current status value interpreted by the appropriate presentation or domain rules.
    let status: CompatibilityStatus
    // Readable explanation associated with this result or feedback event.
    let message: String
}
