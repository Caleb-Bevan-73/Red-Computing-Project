// Separates stable component category identifiers from their user-facing labels and symbols.

import Foundation

nonisolated enum PartKind: String, CaseIterable, Identifiable, Codable {
    case cpu = "CPU"
    case gpu = "GPU"
    case motherboard = "Motherboard"
    case ram = "RAM"
    case storage = "Storage"
    case psu = "PSU"

    var id: String { rawValue }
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
