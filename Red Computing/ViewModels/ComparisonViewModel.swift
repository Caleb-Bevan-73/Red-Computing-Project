// Retains comparison selections across CPU and GPU panels; CPU scores are illustrative.

import Foundation
import Observation

@MainActor
@Observable
final class ComparisonViewModel {
    let comparisonKinds: [PartKind] = [.cpu, .gpu]
    var kind: PartKind = .gpu
    private let catalog: [Part]

    // Retain chart state when the GPU view is temporarily removed by the CPU tab.
    let gpuComparison = GPUComparisonViewModel()

    // These fictional identities deliberately stay separate from catalog IDs.
    // They demonstrate chart presentation and cannot be selected as real hardware.
    let cpuDemoResults = [
        DemoResult(id: "Example CPU A", score: 100),
        DemoResult(id: "Example CPU B", score: 91),
        DemoResult(id: "Example CPU C", score: 76)
    ]

    convenience init() {
        self.init(catalog: ComponentCatalog.parts)
    }

    init(catalog: [Part]) {
        self.catalog = catalog
    }

    var parts: [Part] { catalog.filter { $0.kind == kind } }
}
