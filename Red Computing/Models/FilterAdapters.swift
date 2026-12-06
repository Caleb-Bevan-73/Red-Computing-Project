import Foundation

/// The only category-to-facet mapping. New attributes extend this adapter;
/// matching, summaries, resets and controls consume the same definitions.
enum FilterAdapters {
    static func components(_ kind: PartKind) -> [FilterDefinition<PartOption>] {
        typealias Definition = FilterDefinition<PartOption>
        let socket = Definition(id: .socket, title: "Socket", attribute: .choices(unit: nil) { option in
            switch option.part.specifications {
            case .cpu(let value): .specified(value.socket)
            case .motherboard(let value): .specified(value.socket)
            default: nil
            }
        })
        let generation = Definition(id: .memoryGeneration, title: "Memory generation", attribute: .choices(unit: nil) { option in
            switch option.part.specifications {
            case .cpu(let value): .specified(value.memoryGeneration)
            case .motherboard(let value): .specified(value.memoryGeneration)
            case .ram(let value): .specified(value.generation)
            default: nil
            }
        })
        let attributes: [Definition]
        switch kind {
        case .cpu: attributes = [socket, generation]
        case .motherboard:
            attributes = [socket, Definition(id: .chipset, title: "Chipset", attribute: .choices(unit: nil) {
                if case .motherboard(let value) = $0.part.specifications { .specified(value.chipset) } else { nil }
            }), generation]
        case .ram:
            attributes = [
                Definition(id: .capacity, title: "Total kit capacity", attribute: .choices(unit: .gigabytes) {
                    if case .ram(let value) = $0.part.specifications { .integer(value.capacityGB) } else { nil }
                }), generation,
                Definition(id: .memorySpeed, title: "Memory transfer rate", attribute: .choices(unit: .megatransfersPerSecond) {
                    if case .ram(let value) = $0.part.specifications { .integer(value.speed) } else { nil }
                })
            ]
        case .storage:
            attributes = [
                Definition(id: .capacity, title: "Storage capacity", attribute: .choices(unit: .storageGigabytes) {
                    if case .storage(let value) = $0.part.specifications { .integer(value.capacityGB) } else { nil }
                }),
                Definition(id: .storageInterface, title: "Interface", attribute: .choices(unit: nil) {
                    if case .storage(let value) = $0.part.specifications { .specified(value.interface) } else { nil }
                }),
                Definition(id: .formFactor, title: "Form factor", attribute: .choices(unit: nil) {
                    if case .storage(let value) = $0.part.specifications { .specified(value.formFactor) } else { nil }
                })
            ]
        case .psu:
            attributes = [Definition(id: .minimumWatts, title: "Minimum rated power", attribute: .minimum(unit: .watts) {
                if case .psu(let value) = $0.part.specifications { Double(value.watts) } else { nil }
            })]
        case .gpu: attributes = []
        }
        // This delegates to the existing option result, not a second compatibility rule.
        return attributes + [Definition(id: .hideKnownIncompatible, title: "Hide known incompatible",
                                        attribute: .flag(value: { $0.canSelect }),
                                        explanation: "Conditional and unknown results may remain. Selectable does not mean fully compatible.")]
    }

    static func benchmarks(at resolution: GPUResolution) -> [FilterDefinition<GPUBenchmark>] {
        [FilterDefinition(id: .minimumFPS, title: "Minimum benchmark FPS",
                          attribute: .minimum(unit: .framesPerSecond, value: { $0.fps(at: resolution) }))]
    }

    static let articles: [FilterDefinition<GuideArticle>] = [
        FilterDefinition(id: .articleCategory, title: "Article category",
                         attribute: .choices(unit: nil, value: { .specified($0.category) }))
    ]
}
