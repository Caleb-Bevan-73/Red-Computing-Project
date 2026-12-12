// Resolves contextual learning and the exact motherboard CPU-support reference when available.
// Prepare educational and CPU-support resources relevant to one selected product.
// Resource availability is derived from typed catalog evidence rather than constructing manufacturer URLs.

import Foundation

/// Immutable presentation data for a component's support link and field guide.
struct PartResourceViewModel {
    let part: Part
    // Documented CPU-support citation retained for a manual firmware check.
    let cpuSupportURL: URL?
    let guideArticle: GuideArticle
    let guideTitle: String

    // Derive the educational destination and documented CPU-support citation from the selected part's
    // evidence.
    init(part: Part) {
        self.part = part
        // Only this typed motherboard record supplies an exact CPU-support/BIOS URL.
        // A general product page cannot stand in for evidence of exact CPU support.
        if case .motherboard(let specifications) = part.specifications {
            cpuSupportURL = URL(string: specifications.cpuSupportURL)
        } else {
            cpuSupportURL = nil
        }
        guideArticle = part.kind == .gpu ? .features : .compatibility
        guideTitle = part.kind == .gpu ? "Understand graphics technologies" : "Understand platform compatibility"
    }
}
