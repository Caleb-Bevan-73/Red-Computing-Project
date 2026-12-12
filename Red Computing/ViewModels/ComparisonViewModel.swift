// Retains comparison selections across CPU and GPU panels; keeps CPU and GPU study state independent.
// Keep CPU and GPU presentation models together behind one component-kind selection.
// A comparison selection is separate from the component choices saved in a build.

import Foundation
import Observation

// Observation makes properties read by a view participate in its automatic UI updates.
@MainActor
@Observable
final class ComparisonViewModel {
    let comparisonKinds: [PartKind] = [.cpu, .gpu]
    // Typed category that selects the applicable component or presentation path.
    var kind: PartKind = .gpu
    private let linkedParts: [PartKind: [String: Part]]

    // Retain chart state when the GPU view is temporarily removed by the CPU tab.
    let gpuComparison = GPUComparisonViewModel()

    // Retain CPU controls alongside GPU controls at the parent lifetime. Switching
    // panels changes composition, not which view model owns each study's search/filter state.
    let cpuComparison = CPUComparisonViewModel()

    // Create or accept the comparison presentation models and the available component kinds at the
    // composition boundary.
    convenience init() {
        self.init(catalog: ComponentCatalog.parts)
    }

    // Create or accept the comparison presentation models and the available component kinds at the
    // composition boundary.
    init(catalog: [Part]) {
        var links: [PartKind: [String: Part]] = [:]
        for part in catalog {
            if let id = part.comparisonID { links[part.kind, default: [:]][id] = part }
        }
        linkedParts = links
    }

    // Show notes for the highlighted hardware, rather than rendering hundreds of
    // duplicated catalog cards beneath an already searchable comparison catalog.
    var parts: [Part] {
        let id = kind == .gpu ? gpuComparison.selectedGPU : cpuComparison.selectedCPU
        return linkedParts[kind]?[id].map { [$0] } ?? []
    }
}
