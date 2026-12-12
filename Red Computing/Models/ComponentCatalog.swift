// Provides the curated build parts and their documented specifications and source references.
// Combine the small original catalog with validated bundled supplement records.
// Quick choices remain a subset of the full catalog, rather than replacing searchable products.

import Foundation

/// The curated product data used by the editor and comparison screens.
/// Manufacturer sources and limitations: Documentation/ComponentResearch.txt.
enum ComponentCatalog {
    private static let expanded: Result<[Part], Error> = BuildCatalogSupplement.bundled.flatMap { snapshot in
        Result { try snapshot.extending(legacyParts) }
    }

    // Full selectable catalog exposed to build editing and browsing.
    static var parts: [Part] {
        switch expanded {
        case .success(let parts): parts
        case .failure: legacyParts
        }
    }

    static var loadNotice: String? {
        if case .failure = expanded {
            return String(localized: "The expanded component catalog could not be loaded. Original options remain available. Existing selections are retained; no saved build has been replaced.")
        }
        return nil
    }

    // Original identities and detailed verified paths remain stable for existing saves/imports.
    static let legacyParts: [Part] = [
        Part(id: "7600", name: "Ryzen 5 7600", kind: .cpu,
             detail: "AMD · Ryzen desktop",
             technology: "Explore the Ryzen platform, motherboard requirements, and memory support before selecting your board.",
             resource: "https://www.amd.com/en/products/processors/desktops/ryzen/7000-series/amd-ryzen-5-7600.html",
             specifications: .cpu(CPUSpecifications(socket: "AM5", memoryGeneration: "DDR5", maximumMemoryGB: 128, twoModuleSpeed: 5200, powerBudgetWatts: 100, powerBudgetNote: "100 W planning allowance for the 65 W TDP Ryzen; not a measured maximum. Stock settings, PBO off."))),
        Part(id: "14600k", name: "Core i5-14600K", kind: .cpu,
             detail: "Intel · LGA1700",
             technology: "Supports DDR4 or DDR5 depending on the motherboard. Check the board’s CPU support list and required BIOS version.",
             resource: "https://www.intel.com/content/www/us/en/products/sku/236799/intel-core-i5-processor-14600k-24m-cache-up-to-5-30-ghz/specifications.html",
             specifications: .cpu(CPUSpecifications(socket: "LGA1700", memoryGeneration: "DDR5", maximumMemoryGB: 192, twoModuleSpeed: 5600, powerBudgetWatts: 181, powerBudgetNote: "Intel maximum turbo power: 181 W. Enforce Intel power limits; no overclocking.", additionalMemoryGenerations: ["DDR4"], additionalTwoModuleSpeeds: ["DDR4": 3200]))),
        Part(id: "7800xt", name: "Radeon RX 7800 XT", kind: .gpu,
             detail: "AMD · Radeon graphics",
             technology: "FSR features depend on the game and supported hardware. Upscaling and generated frames are excluded from native raster comparisons.",
             resource: "https://www.amd.com/en/support/downloads/drivers.html/graphics/radeon-rx/radeon-rx-7000-series/amd-radeon-rx-7800-xt.html",
             specifications: .gpu(GPUSpecifications(boardPowerWatts: 263, recommendedPSUWatts: 700, minimum12VAmps: 54, pcieGeneration: 4, pcieLanes: 16, eightPinConnectors: 2, supports16PinCable: false))),
        Part(id: "4070s", name: "GeForce RTX 4070 SUPER", kind: .gpu,
             detail: "NVIDIA · GeForce graphics",
             technology: "DLSS feature support varies by GPU and game. Keep upscaling, frame generation, and ray tracing separate from native raster results.",
             resource: "https://www.nvidia.com/en-us/geforce/graphics-cards/40-series/rtx-4070-family/",
             specifications: .gpu(GPUSpecifications(boardPowerWatts: 220, recommendedPSUWatts: 650, minimum12VAmps: 0, pcieGeneration: 4, pcieLanes: 16, eightPinConnectors: 2, supports16PinCable: true))),
        Part(id: "tuf-b650-plus-wifi", name: "ASUS TUF GAMING B650-PLUS WIFI", kind: .motherboard,
             detail: "AMD B650 · AM5 · ATX · DDR5",
             technology: "Ryzen 5 7600 is on ASUS’s CPU support list (all BIOS versions). Four DIMM slots. Install the GPU in the primary x16 slot; M.2_3 disables the secondary x16 slot.",
             resource: "https://www.asus.com/us/motherboards-components/motherboards/tuf-gaming/tuf-gaming-b650-plus-wifi/techspec/",
             specifications: .motherboard(MotherboardSpecifications(
                socket: "AM5", chipset: "B650", supportedCPUs: ["7600": .allVersions],
                cpuSupportURL: "https://www.asus.com/motherboards-components/motherboards/tuf-gaming/tuf-gaming-b650-plus-wifi/helpdesk_cpu?model2Name=TUF-GAMING-B650-PLUS-WIFI",
                memoryGeneration: "DDR5", memorySlots: 4, maximumMemoryGB: 256, memorySpeed: 5200,
                memoryProfile: "EXPO", gpuSlotGeneration: 4, gpuSlotLanes: 16,
                storageInterface: "PCIe NVMe", storageFormFactors: ["M.2 2280"],
                recommendedStorageSlot: "M.2_2 (PCIe 4.0 x4)",
                installationNote: "Use the primary PCIEX16_1 GPU slot. M.2_3 disables secondary PCIEX16_2; the recommended M.2_2 avoids this sharing.",
                epsConnectors: 2, powerConnectionNote: "24-pin ATX plus 8-pin and 4-pin CPU power; use two EPS 4+4 cables."))),
        Part(id: "tuf-z790-plus-wifi", name: "ASUS TUF GAMING Z790-PLUS WIFI", kind: .motherboard,
             detail: "Intel Z790 · LGA1700 · ATX · DDR5 (not D4)",
             technology: "Core i5-14600K requires BIOS 1205 or later. Confirm installed BIOS before assembly and follow ASUS’s current update instructions. Four DIMM slots.",
             resource: "https://www.asus.com/motherboards-components/motherboards/tuf-gaming/tuf-gaming-z790-plus-wifi/techspec/",
             specifications: .motherboard(MotherboardSpecifications(
                socket: "LGA1700", chipset: "Z790", supportedCPUs: ["14600k": .minimum("1205")],
                cpuSupportURL: "https://www.asus.com/in/supportonly/tuf%20gaming%20z790-plus%20wifi/helpdesk_qvl_cpu/",
                memoryGeneration: "DDR5", memorySlots: 4, maximumMemoryGB: 128, memorySpeed: 5600,
                memoryProfile: "XMP", gpuSlotGeneration: 5, gpuSlotLanes: 16,
                storageInterface: "PCIe NVMe", storageFormFactors: ["M.2 2280"],
                recommendedStorageSlot: "M.2_2 (chipset PCIe 4.0 x4)",
                installationNote: "Use the primary PCIe 5.0 x16 GPU slot. M.2_2 is a documented chipset connection; secondary full-length slots do not provide x16 lanes.",
                epsConnectors: 2, powerConnectionNote: "24-pin ATX plus two 8-pin CPU power connections; use both EPS 4+4 cables."))),
        Part(id: "KF548C38BBK2-32", name: "Kingston FURY Beast 32 GB kit", kind: .ram,
             detail: "2 × 16 GB · DDR5-4800 · KF548C38BBK2-32",
             technology: "288-pin unbuffered kit; default Plug N Play 4800 CL38 at 1.1 V, with XMP 3.0. Use A2/B2 slots. Exact kit QVL validation and profile operation on these boards have not been verified.",
             resource: "https://www.kingston.com/datasheets/KF548C38BBK2-32.pdf",
             specifications: .ram(MemorySpecifications(generation: "DDR5", modules: 2, capacityGB: 32, speed: 4800, profile: "XMP"))),
        Part(id: "KF548C38BBK2-64", name: "Kingston FURY Beast 64 GB kit", kind: .ram,
             detail: "2 × 32 GB · DDR5-4800 · KF548C38BBK2-64",
             technology: "288-pin unbuffered kit; default Plug N Play 4800 CL38 at 1.1 V, with XMP 3.0. More capacity for demanding workloads. Exact kit QVL validation and profile operation have not been verified.",
             resource: "https://www.kingston.com/datasheets/KF548C38BBK2-64.pdf",
             specifications: .ram(MemorySpecifications(generation: "DDR5", modules: 2, capacityGB: 64, speed: 4800, profile: "XMP"))),
        Part(id: "MZ-V9P1T0BW", name: "Samsung 990 PRO 1 TB", kind: .storage,
             detail: "PCIe 4.0 x4 NVMe · M.2 2280 · MZ-V9P1T0BW",
             technology: "Bare drive, without an attached heatsink. One drive per build. Use the recommended motherboard M.2 slot and its heatsink; check firmware with Samsung’s tools.",
             resource: "https://download.semiconductor.samsung.com/resources/data-sheet/Samsung_NVMe_SSD_990_PRO_Datasheet_Rev.1.0_10129514049640.pdf",
             specifications: .storage(StorageSpecifications(interface: "PCIe NVMe", formFactor: "M.2 2280", capacityGB: 1000))),
        Part(id: "MZ-V9P2T0BW", name: "Samsung 990 PRO 2 TB", kind: .storage,
             detail: "PCIe 4.0 x4 NVMe · M.2 2280 · MZ-V9P2T0BW",
             technology: "Twice the capacity of the 1 TB option, with the same interface and bare-drive form factor. Use the motherboard M.2 heatsink. Usable formatted capacity is lower.",
             resource: "https://download.semiconductor.samsung.com/resources/data-sheet/Samsung_NVMe_SSD_990_PRO_Datasheet_Rev.1.0_10129514049640.pdf",
             specifications: .storage(StorageSpecifications(interface: "PCIe NVMe", formFactor: "M.2 2280", capacityGB: 2000))),
        Part(id: "CP-9020295", name: "Corsair RM750e (2025)", kind: .psu,
             detail: "750 W · ATX 3.1 · CP-9020295",
             technology: "Fully modular; 62.5 A on +12 V. Includes 24-pin ATX, two EPS 4+4 cables, and alternative native 16-pin or dual 6+2 GPU cabling. Use only the supplied, matching cables.",
             resource: "https://www.corsair.com/uk/en/explorer/diy-builder/power-supply-units/corsair-rme-series-2025/",
             specifications: .psu(PowerSupplySpecifications(watts: 750, twelveVoltAmps: 62.5, atx24PinConnectors: 1, epsConnectors: 2, eightPinGPUConnectors: 2, native16PinWatts: 600, independentEPSCables: 2))),
        Part(id: "CP-9020296", name: "Corsair RM850e (2025)", kind: .psu,
             detail: "850 W · ATX 3.1 · CP-9020296",
             technology: "More power headroom; 70.8 A on +12 V. Same supported cabling paths as the 750 W option. Both are 140 × 150 × 86 mm; case mounting and cable clearance still need checking.",
             resource: "https://www.corsair.com/uk/en/explorer/diy-builder/power-supply-units/corsair-rme-series-2025/",
             specifications: .psu(PowerSupplySpecifications(watts: 850, twelveVoltAmps: 70.8, atx24PinConnectors: 1, epsConnectors: 2, eightPinGPUConnectors: 2, native16PinWatts: 600, independentEPSCables: 2)))
    ]
}
