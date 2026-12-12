// Checks documented component relationships without treating missing specifications as a pass.
// Compare selected catalog specifications and return individual compatibility findings.
// Missing evidence remains unknown; these checks do not certify an entire physical PC.

import Foundation

/// Evaluates the catalog's documented installation path, not a complete physical PC.
/// No state is changed here; unknown information never becomes a passing check.
enum BuildCompatibility {
    /// Prepared once per catalog for candidate browsing. Preserve the original
    /// first-match policy even if malformed source data repeats a category/ID.
    struct CatalogIndex {
        // Catalog values or lookups owned by this component; selection rules remain separate.
        private var parts: [PartKind: [String: Part]] = [:]

        init(_ catalog: [Part]) {
            for part in catalog where parts[part.kind]?[part.id] == nil {
                parts[part.kind, default: [:]][part.id] = part
            }
        }

        // Resolve a category/ID pair from the prepared lookup; absence remains an unavailable product.
        func part(_ kind: PartKind, id: String) -> Part? { parts[kind]?[id] }
    }

    // Resolve the selected parts, then collect findings for the entire supported build configuration.
    static func evaluate(_ configuration: BuildConfiguration, catalog: [Part]) -> [CompatibilityCheck] {
        evaluate(configuration) { kind in
            catalog.first { $0.kind == kind && $0.id == configuration[kind] }
        }
    }

    // Resolve the selected parts, then collect findings for the entire supported build configuration.
    private static func evaluate(_ configuration: BuildConfiguration, part: (PartKind) -> Part?) -> [CompatibilityCheck] {
        var checks = PartKind.allCases.compactMap { kind -> CompatibilityCheck? in
            guard !configuration[kind].isEmpty, part(kind) == nil else { return nil }
            return check("missing-\(kind.rawValue)", [kind], .unknown, "\(kind.title): the saved component is unavailable in this catalog.")
        }
        checks.append(cpuBoard(cpu: part(.cpu), board: part(.motherboard)))
        checks += memory(cpu: part(.cpu), board: part(.motherboard), ram: part(.ram))
        checks.append(storage(board: part(.motherboard), drive: part(.storage)))
        checks.append(graphics(cpu: part(.cpu), board: part(.motherboard), gpu: part(.gpu)))
        checks += power(cpu: part(.cpu), gpu: part(.gpu), board: part(.motherboard), psu: part(.psu))
        checks.append(check("physical", [], .unknown,
                            "Case dimensions, ATX motherboard/PSU mounting, GPU and cable clearance, CPU cooling, and front-panel connections are not checked. This is not a fully verified PC."))
        return checks
    }

    // Temporarily substitute a candidate into a value copy so browsing can assess it without editing the
    // real build.
    static func checks(for candidate: Part, in configuration: BuildConfiguration, catalog: [Part]) -> [CompatibilityCheck] {
        var proposed = configuration
        proposed[candidate.kind] = candidate.id
        return evaluate(proposed, catalog: catalog).filter { $0.kinds.contains(candidate.kind) }
    }

    // Temporarily substitute a candidate into a value copy so browsing can assess it without editing the
    // real build.
    static func checks(for candidate: Part, in configuration: BuildConfiguration, catalog: CatalogIndex) -> [CompatibilityCheck] {
        var proposed = configuration
        proposed[candidate.kind] = candidate.id
        return evaluate(proposed) { kind in catalog.part(kind, id: proposed[kind]) }
            .filter { $0.kinds.contains(candidate.kind) }
    }

    // Construct a consistently identified finding so separate views can render the same result predictably.
    private static func check(_ id: String, _ kinds: Set<PartKind>, _ status: CompatibilityStatus, _ message: String) -> CompatibilityCheck {
        CompatibilityCheck(id: id, kinds: kinds, status: status, message: message)
    }

    // Check documented socket and exact CPU-support evidence, keeping firmware qualifications explicit.
    private static func cpuBoard(cpu: Part?, board: Part?) -> CompatibilityCheck {
        let kinds: Set<PartKind> = [.cpu, .motherboard]
        guard let cpu, let board,
              case .cpu(let processor) = cpu.specifications,
              case .motherboard(let motherboard) = board.specifications,
              let cpuSocket = processor.socket, let boardSocket = motherboard.socket else {
            return check("cpu-board", kinds, .unknown, "CPU/motherboard: select both parts with documented specifications.")
        }
        guard cpuSocket == boardSocket else {
            return check("cpu-board", kinds, .incompatible, "\(cpu.name) uses \(cpuSocket); \(board.name) uses \(boardSocket). Remove or replace the conflicting part.")
        }
        // Socket compatibility and vendor-listed CPU support are separate evidence.
        // A missing exact CPU entry is unknown, even if the socket names already match.
        guard let bios = motherboard.supportedCPUs[cpu.id] else {
            return check("cpu-board", kinds, .unknown, "Matching sockets are insufficient: exact CPU support on this \(motherboard.chipset) board has not been documented.")
        }
        switch bios {
        case .allVersions:
            return check("cpu-board", kinds, .compatible, "CPU/motherboard: \(cpuSocket) and \(motherboard.chipset); ASUS lists this exact CPU with all BIOS versions.")
        case .minimum(let version):
            return check("cpu-board", kinds, .conditional, "CPU/motherboard: exact CPU supported on \(motherboard.chipset) with BIOS \(version) or later. Installed BIOS is unknown. Confirm it and follow ASUS update instructions before assembly.")
        }
    }

    // Check known memory incompatibilities first, then qualify capacity, module count, speed, and kit
    // support.
    private static func memory(cpu: Part?, board: Part?, ram: Part?) -> [CompatibilityCheck] {
        let kinds: Set<PartKind> = [.cpu, .motherboard, .ram]
        guard let ram, case .ram(let kit) = ram.specifications else {
            return [check("memory", kinds, .unknown, "RAM: select a CPU, motherboard, and memory kit to check generation, slots, and capacity.")]
        }
        let processor: CPUSpecifications?
        if let cpu, case .cpu(let value) = cpu.specifications { processor = value } else { processor = nil }
        let motherboard: MotherboardSpecifications?
        if let board, case .motherboard(let value) = board.specifications { motherboard = value } else { motherboard = nil }
        // A missing part or limit must not hide a conflict already established by another part.
        if processor?.memoryGenerations.map({ !$0.contains(kit.generation) }) == true
            || motherboard?.memoryGeneration.map({ $0 != kit.generation }) == true {
            return [check("memory", kinds, .incompatible, "RAM generation conflicts with the selected CPU or motherboard. DDR4 and DDR5 are not interchangeable.")]
        }
        let capacities = [processor?.maximumMemoryGB, motherboard?.maximumMemoryGB].compactMap { $0 }
        if kit.modules <= 0 || kit.capacityGB <= 0
            || motherboard?.memorySlots.map({ kit.modules > $0 }) == true
            || capacities.contains(where: { kit.capacityGB > $0 }) {
            return [check("memory", kinds, .incompatible, "The RAM kit exceeds the available DIMM slots or CPU/motherboard capacity limit.")]
        }
        guard let processor, let motherboard else {
            return [check("memory", kinds, .unknown, "RAM: select a CPU, motherboard, and memory kit to check generation, slots, and capacity.")]
        }
        let generations = [processor.memoryGeneration, motherboard.memoryGeneration].compactMap { $0 }
        let qualification = check("memory-qualification", kinds, .unknown,
            "Exact kit QVL qualification is unverified. \(kit.profile) is the kit’s advertised profile; this board advertises \(motherboard.memoryProfile). Basic compatibility does not guarantee profile timings or stability. Start with automatic defaults and verify the exact kit with the manufacturer.")
        guard generations.count == 2, capacities.count == 2, let capacity = capacities.min(),
              let slots = motherboard.memorySlots else {
            return [check("memory", kinds, .unknown,
                          "RAM: some CPU or motherboard generation, slot or capacity specifications are undocumented. Verify the exact parts before purchasing."), qualification]
        }
        let speeds = [processor.twoModuleSpeeds?[kit.generation], motherboard.memorySpeed].compactMap { $0 }
        let withinSpeed = kit.modules == 2 && speeds.count == 2 && speeds.allSatisfy { kit.speed <= $0 }
        return [
            check("memory", kinds, withinSpeed ? .compatible : .conditional,
                  "Basic RAM check: \(kit.modules) modules, \(kit.capacityGB) GB \(kit.generation); limit \(capacity) GB, \(slots) slots. \(withinSpeed ? "\(kit.speed) MT/s is within documented two-module speeds. Check the manual for DIMM placement." : "Speed for this module configuration needs manual verification.")"),
            qualification
        ]
    }

    // Match the documented interface and physical size, then report the slot and installation assumptions.
    private static func storage(board: Part?, drive: Part?) -> CompatibilityCheck {
        let kinds: Set<PartKind> = [.motherboard, .storage]
        guard let board, let drive,
              case .motherboard(let motherboard) = board.specifications,
              case .storage(let storage) = drive.specifications else {
            return check("storage", kinds, .unknown, "Storage: select a motherboard and drive to check interface and slot size.")
        }
        guard storage.interface == motherboard.storageInterface,
              motherboard.storageFormFactors.contains(storage.formFactor) else {
            return check("storage", kinds, .incompatible, "The drive interface or form factor does not fit the documented motherboard connection.")
        }
        return check("storage", kinds, .conditional,
                     "\(storage.formFactor) \(storage.interface) fits \(motherboard.recommendedStorageSlot). This one-drive build assumes that slot is free. \(motherboard.installationNote)")
    }

    // Check the documented graphics connection and bandwidth path; physical enclosure fit is outside this
    // rule.
    private static func graphics(cpu: Part?, board: Part?, gpu: Part?) -> CompatibilityCheck {
        let kinds: Set<PartKind> = [.cpu, .motherboard, .gpu]
        // Slot type is independent of missing CPU/BIOS evidence.
        if let board, let gpu, case .motherboard(let motherboard) = board.specifications,
           case .gpu(let graphics) = gpu.specifications,
           let boardInterface = motherboard.gpuInterface, let gpuInterface = graphics.interface,
           boardInterface != gpuInterface {
            return check("graphics-slot", kinds, .incompatible,
                         "This GPU uses \(gpuInterface); the documented motherboard connection is \(boardInterface). Choose a matching slot.")
        }
        guard let cpu, let board, let gpu,
              case .motherboard(let motherboard) = board.specifications,
              case .gpu(let graphics) = gpu.specifications,
              motherboard.supportedCPUs[cpu.id] != nil,
              let gpuInterface = graphics.interface else {
            return check("graphics-slot", kinds, .unknown, "GPU interface: requires a documented CPU/motherboard pairing and GPU specifications.")
        }
        guard gpuInterface == "PCIe" else {
            return check("graphics-slot", kinds, .incompatible, "This GPU uses \(gpuInterface); the documented primary motherboard slot is PCIe. Choose a matching connection.")
        }
        guard let gpuLanes = graphics.pcieLanes, let gpuGeneration = graphics.pcieGeneration,
              let boardLanes = motherboard.gpuSlotLanes, let boardGeneration = motherboard.gpuSlotGeneration else {
            return check("graphics-slot", kinds, .unknown, "GPU interface: requires a documented CPU/motherboard pairing and GPU specifications.")
        }
        guard boardLanes >= gpuLanes else {
            return check("graphics-slot", kinds, .conditional, "The documented slot has fewer lanes than the GPU. Verify reduced-bandwidth operation.")
        }
        return check("graphics-slot", kinds, .compatible,
                     "GPU interface: PCIe \(gpuGeneration).0 x\(gpuLanes) works in the primary PCIe \(boardGeneration).0 x\(boardLanes) slot, negotiating the lower generation. Physical card fit, firmware and driver support remain unchecked.")
    }

    // Combine published PSU guidance, explicit planning allowances, and connector evidence into separate
    // findings.
    private static func power(cpu: Part?, gpu: Part?, board: Part?, psu: Part?) -> [CompatibilityCheck] {
        var result: [CompatibilityCheck] = []
        let powerKinds: Set<PartKind> = [.cpu, .gpu, .psu]
        if let gpu, let psu, case .gpu(let graphics) = gpu.specifications,
           case .psu(let supply) = psu.specifications,
           let guidance = graphics.recommendedPSUWatts, let minimumAmps = graphics.minimum12VAmps {
            var target: Int?
            if let cpu, case .cpu(let processor) = cpu.specifications,
               let cpuWatts = processor.powerBudgetWatts, let gpuWatts = graphics.boardPowerWatts {
                // Planning allowance, not measured consumption: 100 W for other parts,
                // plus 25% reserve, rounded up. Never undercut manufacturer PSU guidance.
                target = max(((cpuWatts + gpuWatts + 100) * 125 + 99) / 100, guidance)
            }
            let meetsGuidance = supply.watts >= guidance
                && (minimumAmps == 0 || supply.twelveVoltAmps > minimumAmps)
            let planning: String
            if let target, let cpu, case .cpu(let processor) = cpu.specifications,
               let cpuWatts = processor.powerBudgetWatts, let gpuWatts = graphics.boardPowerWatts {
                planning = "Planning target \(target) W. Estimate: (\(cpuWatts) W CPU + \(gpuWatts) W GPU + 100 W other parts) × 1.25, rounded up, or GPU guidance if higher. \(processor.powerBudgetNote) \(supply.watts < target ? "Below the planning target; choose more capacity." : "Meets the planning target.")"
            } else {
                planning = "CPU/GPU planning-power inputs are incomplete; a complete build recommendation is unknown."
            }
            result.append(check("power-budget", powerKinds,
                                !meetsGuidance ? .incompatible : (target == nil ? .unknown : .conditional),
                                "\(supply.watts) W PSU; GPU guidance: at least \(guidance) W\(minimumAmps > 0 ? " and >\(minimumAmps.formatted()) A on +12 V" : ""). \(planning) Reference specifications only; exact partner cards, additional devices and tuning require a fresh check."))
        } else {
            result.append(check("power-budget", powerKinds, .unknown,
                                "Power budget: CPU/GPU manufacturer guidance or PSU specifications are missing. No complete power recommendation is confirmed."))
        }
        // Cable evidence is independent of the CPU's planning allowance.
        if let gpu, let psu, case .gpu(let graphics) = gpu.specifications,
           case .psu(let supply) = psu.specifications,
           let supports16Pin = graphics.supports16PinCable, let connectors = graphics.eightPinConnectors {
            let native = supports16Pin && graphics.required16PinWatts.map { supply.native16PinWatts >= $0 } == true
            let eightPin = (connectors > 0 || !supports16Pin) && supply.eightPinGPUConnectors >= connectors
            result.append(check("gpu-power", [.gpu, .psu], native || eightPin ? .conditional : .incompatible,
                                native
                                ? "GPU power: use the supplied native \(supply.native16PinWatts) W 16-pin cable for \(gpu.name); fully seat it. Confirm the exact card and cable rating."
                                : "GPU power: documented alternative needs \(connectors) PCIe 8-pin connectors; supply path provides \(supply.eightPinGPUConnectors). Use only matching PSU cables, never EPS cables. Confirm the exact card and independent cable requirements."))
        } else {
            result.append(check("gpu-power", [.gpu, .psu], .unknown,
                                "GPU power connections are undocumented. Verify the exact card, connector count and cable rating."))
        }
        if let board, let psu,
           case .motherboard(let motherboard) = board.specifications,
           case .psu(let supply) = psu.specifications, let eps = motherboard.epsConnectors {
            let enough = supply.atx24PinConnectors >= 1 && supply.epsConnectors >= eps
            let independent = supply.independentEPSCables.map { $0 >= eps } == true
            let status: CompatibilityStatus = !enough ? .incompatible : (independent ? .compatible : .conditional)
            result.append(check("board-power", [.motherboard, .psu], status,
                                "Motherboard power: \(motherboard.powerConnectionNote) PSU provides \(supply.atx24PinConnectors) ATX and \(supply.epsConnectors) EPS connectors. \(independent ? "Independent EPS cable count meets this documented path." : "Two connector ends may share a pigtail cable. Independent EPS cable coverage is not confirmed; check the exact motherboard, CPU power limits and PSU instructions.") GPU power uses a separate PSU port."))
        } else {
            result.append(check("board-power", [.motherboard, .psu], .unknown, "Motherboard power: select a board and PSU to check ATX and EPS connections."))
        }
        return result
    }
}
