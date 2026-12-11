// Defines typed hardware specifications so compatibility rules compare explicit values and units.

import Foundation

enum ComponentSpecifications: Hashable {
    // Unknown is a real state, not a default specification with zero-valued facts.
    // Compatibility evaluators must explicitly obtain the required typed specification.
    case unknown
    case cpu(CPUSpecifications)
    case gpu(GPUSpecifications)
    case motherboard(MotherboardSpecifications)
    case ram(MemorySpecifications)
    case storage(StorageSpecifications)
    case psu(PowerSupplySpecifications)
}

/// Partial catalog facts remain nil; a benchmark entry is not a complete installation specification.
struct CPUSpecifications: Hashable, Codable {
    let socket: String?
    let memoryGenerations: [String]?
    var memoryGeneration: String? { memoryGenerations?.sorted().joined(separator: " / ") }
    let maximumMemoryGB: Int?
    // Transfer rate is stored in MT/s for the documented two-module configuration;
    // this is not a universal maximum for every DIMM count or overclocked profile.
    let twoModuleSpeeds: [String: Int]?
    let powerBudgetWatts: Int?
    let powerBudgetNote: String

    init(socket: String?, memoryGeneration: String?, maximumMemoryGB: Int?, twoModuleSpeed: Int?,
         powerBudgetWatts: Int?, powerBudgetNote: String, additionalMemoryGenerations: [String] = [],
         additionalTwoModuleSpeeds: [String: Int] = [:]) {
        self.socket = socket
        memoryGenerations = memoryGeneration.map { [$0] + additionalMemoryGenerations }
        self.maximumMemoryGB = maximumMemoryGB
        var speeds = additionalTwoModuleSpeeds
        if let memoryGeneration, let twoModuleSpeed { speeds[memoryGeneration] = twoModuleSpeed }
        twoModuleSpeeds = speeds.isEmpty ? nil : speeds
        self.powerBudgetWatts = powerBudgetWatts
        self.powerBudgetNote = powerBudgetNote
    }
}

struct GPUSpecifications: Hashable, Codable {
    let boardPowerWatts: Int?
    // Older PCI/AGP and proprietary desktop modules are not PCIe cards.
    var interface: String? = "PCIe"
    let recommendedPSUWatts: Int?
    let minimum12VAmps: Double?
    let pcieGeneration: Int?
    let pcieLanes: Int?
    let eightPinConnectors: Int?
    let supports16PinCable: Bool?
    // A supported connector still needs a documented cable rating; nil is unknown.
    var required16PinWatts: Int? = 300
}

/// Expresses manufacturer-listed support, not the BIOS currently installed on a user's board.
enum BIOSRequirement: Hashable, Codable {
    case allVersions
    case minimum(String)
}

struct MotherboardSpecifications: Hashable, Codable {
    let socket: String?
    let chipset: String
    // Keys are exact catalog CPU IDs. Socket equality alone cannot establish
    // support; the evaluator must also find this CPU in the board's support table.
    let supportedCPUs: [String: BIOSRequirement]
    let cpuSupportURL: String
    let memoryGeneration: String?
    let memorySlots: Int?
    let maximumMemoryGB: Int?
    let memorySpeed: Int?
    let memoryProfile: String
    var gpuInterface: String? = "PCIe"
    let gpuSlotGeneration: Int?
    let gpuSlotLanes: Int?
    let storageInterface: String
    let storageFormFactors: [String]
    let recommendedStorageSlot: String
    let installationNote: String
    let epsConnectors: Int?
    let powerConnectionNote: String
}

/// Describes the whole kit: capacity is total GB, modules is DIMM count, and speed is MT/s.
struct MemorySpecifications: Hashable, Codable {
    let generation: String
    let modules: Int
    let capacityGB: Int
    let speed: Int
    let profile: String
}

/// Uses advertised decimal capacity in GB, independently of filesystem capacity or binary GiB.
struct StorageSpecifications: Hashable, Codable {
    let interface: String
    let formFactor: String
    let capacityGB: Int
}

struct PowerSupplySpecifications: Hashable, Codable {
    let watts: Int
    let twelveVoltAmps: Double
    let atx24PinConnectors: Int
    let epsConnectors: Int
    // Two GPU connectors supplied by the included 12V-2x6-to-dual-6+2 cable.
    // This cable and the native 16-pin GPU cable are alternative uses of one PSU port.
    let eightPinGPUConnectors: Int
    let native16PinWatts: Int
    // A pigtail may expose two EPS ends on one cable; do not equate those counts.
    var independentEPSCables: Int? = nil
}
