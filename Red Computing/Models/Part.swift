// Represents a catalog component; missing specifications remain explicitly unknown.
// Describe one selectable catalog product and its typed installation evidence.
// A build stores this product's ID; comparison IDs provide a separate optional cross-reference.

import Foundation

struct Part: Identifiable, Hashable {
    // Identifies this value within its owning collection or stored snapshot.
    let id: String
    // Readable name kept separately from the identifier used to resolve this record.
    let name: String
    // Typed category that selects the applicable component or presentation path.
    let kind: PartKind
    // Additional readable context shown with the primary product or record name.
    let detail: String
    // Catalog-provided technology description; it is not inferred from a benchmark score.
    let technology: String
    // Resource reference supplied by the model rather than a URL guessed by a view.
    let resource: String

    // Typed hardware facts consumed by compatibility rules; unavailable facts stay explicitly absent.
    var specifications: ComponentSpecifications = .unknown
    // Links catalog identity to Compare without changing existing saved-build IDs.
    var comparisonID: String? = nil
    // Marks products eligible for the short convenience picker; the full browser remains separate.
    var isQuickChoice = false
}
