// Connects each domain model to the typed fields that its filter controls may inspect.
// Choose which typed attributes can be filtered for each screen's data.
// The shared filter engine consumes these extractors instead of parsing product names.

import Foundation

/// The only category-to-facet mapping. New attributes extend this adapter;
/// matching, summaries, resets and controls consume the same definitions.
enum FilterAdapters {
    // Describe filter capabilities from the selected component kind's typed specification fields.
    static func components(_ kind: PartKind) -> [FilterDefinition<PartOption>] {
        // Each definition stores a typed extractor closure; it does not evaluate a
        // selection yet. The shared engine later runs these extractors against candidate options.
        typealias Definition = FilterDefinition<PartOption>
        let socket = Definition(id: .socket, title: "Socket", attribute: .choices(unit: nil) { option in
            switch option.part.specifications {
            case .cpu(let value): value.socket.flatMap { .specified($0) }
            case .motherboard(let value): value.socket.flatMap { .specified($0) }
            default: nil
            }
        })
        let generation = Definition(id: .memoryGeneration, title: "Memory generation", attribute: .multipleChoices(unit: nil) { option in
            switch option.part.specifications {
            case .cpu(let value): (value.memoryGenerations ?? []).compactMap { .specified($0) }
            case .motherboard(let value): value.memoryGeneration.flatMap { FilterChoiceValue.specified($0) }.map { [$0] } ?? []
            case .ram(let value): FilterChoiceValue.specified(value.generation).map { [$0] } ?? []
            default: []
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

    // Expose the study's numeric unit as a minimum filter instead of assuming every measurement is FPS.
    // Use the selected study's unit for the same numeric predicate. Changing the
    // label to FPS must never imply conversion of an index or another workload's score.
    static func comparison(unit: String) -> [FilterDefinition<GPUComparisonPoint>] {
        [FilterDefinition(id: .minimumBenchmark, title: "Minimum benchmark value",
                          attribute: .minimum(unit: unit == "FPS" ? .framesPerSecond : .benchmark(unit),
                                              value: { $0.measurement.value }))]
    }

    static let articles: [FilterDefinition<GuideArticle>] = [
        FilterDefinition(id: .articleCategory, title: "Article category",
                         attribute: .choices(unit: nil, value: { .specified($0.category) }))
    ]
}
