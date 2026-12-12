// Defines typed hardware specifications so compatibility rules compare explicit values and units.
// Represent installation and power facts with typed, category-specific structures.
// Optional fields express missing source evidence; a missing value is not a zero specification.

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
    // Documented CPU socket used by compatibility matching.
    let socket: String?
    // Documented supported memory generations; support can depend on the motherboard used.
    let memoryGenerations: [String]?
    var memoryGeneration: String? { memoryGenerations?.sorted().joined(separator: " / ") }
    // Documented capacity ceiling in gigabytes, not the capacity currently installed.
    let maximumMemoryGB: Int?
    // Transfer rate is stored in MT/s for the documented two-module configuration;
    // this is not a universal maximum for every DIMM count or overclocked profile.
    let twoModuleSpeeds: [String: Int]?
    // Power planning input supplied by the source; it is not a measurement of whole-system consumption.
    let powerBudgetWatts: Int?
    // Source explanation qualifying the processor power-planning value.
    let powerBudgetNote: String

    // Retain the supplied CPU facts and normalize the supported-memory representation used by compatibility
    // checks.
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
    // Published graphics-board power input when available.
    let boardPowerWatts: Int?
    // Older PCI/AGP and proprietary desktop modules are not PCIe cards.
    var interface: String? = "PCIe"
    // Manufacturer guidance for PSU capacity, kept distinct from estimated component power.
    let recommendedPSUWatts: Int?
    // Documented minimum current guidance for the PSU twelve-volt rail.
    let minimum12VAmps: Double?
    // Documented PCI Express generation used when checking the connection.
    let pcieGeneration: Int?
    // Documented PCI Express lane count used when checking available bandwidth.
    let pcieLanes: Int?
    // Number of required eight-pin GPU power connectors when documented.
    let eightPinConnectors: Int?
    // Whether the supplied evidence allows the native sixteen-pin power-cable path.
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
    // Documented CPU socket used by compatibility matching.
    let socket: String?
    let chipset: String
    // Keys are exact catalog CPU IDs. Socket equality alone cannot establish
    // support; the evaluator must also find this CPU in the board's support table.
    let supportedCPUs: [String: BIOSRequirement]
    // Documented CPU-support citation retained for a manual firmware check.
    let cpuSupportURL: String
    let memoryGeneration: String?
    // Documented physical DIMM-slot count on the motherboard.
    let memorySlots: Int?
    // Documented capacity ceiling in gigabytes, not the capacity currently installed.
    let maximumMemoryGB: Int?
    // Documented motherboard memory-speed value used by the basic check.
    let memorySpeed: Int?
    // Advertised memory-profile support; this does not prove exact kit qualification.
    let memoryProfile: String
    // Documented graphics expansion interface for the motherboard.
    var gpuInterface: String? = "PCIe"
    // PCI Express generation available on the documented primary graphics slot.
    let gpuSlotGeneration: Int?
    // Lane count available on the documented primary graphics slot.
    let gpuSlotLanes: Int?
    // Documented storage connection type accepted by the board.
    let storageInterface: String
    // Supported physical drive sizes for the documented storage connection.
    let storageFormFactors: [String]
    // Named storage slot assumed by the one-drive compatibility check.
    let recommendedStorageSlot: String
    // Source installation caveats that must remain visible with a conditional fit result.
    let installationNote: String
    // Documented EPS connector count; independent cable count is represented separately where known.
    let epsConnectors: Int?
    // Readable qualification of the motherboard power-connection requirements.
    let powerConnectionNote: String
}

/// Describes the whole kit: capacity is total GB, modules is DIMM count, and speed is MT/s.
struct MemorySpecifications: Hashable, Codable {
    // Request sequence used to ignore a completion belonging to an older media preparation.
    let generation: String
    // Number of memory modules in this kit.
    let modules: Int
    // Advertised capacity in gigabytes; formatting may show exact decimal terabyte multiples.
    let capacityGB: Int
    // Advertised memory transfer rate in megatransfers per second.
    let speed: Int
    // Advertised memory profile, retained separately from automatic/default operating guarantees.
    let profile: String
}

/// Uses advertised decimal capacity in GB, independently of filesystem capacity or binary GiB.
struct StorageSpecifications: Hashable, Codable {
    let interface: String
    // Physical size designation used to match a component to its supported connection.
    let formFactor: String
    // Advertised capacity in gigabytes; formatting may show exact decimal terabyte multiples.
    let capacityGB: Int
}

struct PowerSupplySpecifications: Hashable, Codable {
    // Published PSU capacity in watts.
    let watts: Int
    // Published current capability of the PSU twelve-volt rail.
    let twelveVoltAmps: Double
    // Documented count of main motherboard power connectors.
    let atx24PinConnectors: Int
    // Documented EPS connector count; independent cable count is represented separately where known.
    let epsConnectors: Int
    // Two GPU connectors supplied by the included 12V-2x6-to-dual-6+2 cable.
    // This cable and the native 16-pin GPU cable are alternative uses of one PSU port.
    let eightPinGPUConnectors: Int
    // Documented native sixteen-pin cable power rating, when present.
    let native16PinWatts: Int
    // A pigtail may expose two EPS ends on one cable; do not equate those counts.
    var independentEPSCables: Int? = nil
}
