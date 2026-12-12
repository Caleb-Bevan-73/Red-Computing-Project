// Separates stable component category identifiers from their user-facing labels and symbols.
// Enumerate the component categories supported by a build configuration.
// The stable raw values identify categories, while titles supply readable interface labels.

import Foundation

nonisolated enum PartKind: String, CaseIterable, Identifiable, Codable {
    case cpu = "CPU"
    case gpu = "GPU"
    case motherboard = "Motherboard"
    case ram = "RAM"
    case storage = "Storage"
    case psu = "PSU"

    // Identifies this value within its owning collection or stored snapshot.
    var id: String { rawValue }
    // Text used as the visible title or control label for this value.
    var title: String {
        switch self {
        case .cpu: String(localized: "Processor")
        case .gpu: String(localized: "Graphics card")
        case .motherboard: String(localized: "Motherboard")
        case .ram: String(localized: "Memory kit")
        case .storage: String(localized: "Storage drive")
        case .psu: String(localized: "Power supply")
        }
    }
}
