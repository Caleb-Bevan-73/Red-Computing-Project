// Resolves contextual learning and the exact motherboard CPU-support reference when available.

import Foundation

/// Immutable presentation data for a component's support link and field guide.
struct PartResourceViewModel {
    let part: Part
    let cpuSupportURL: URL?
    let guideArticle: GuideArticle
    let guideTitle: String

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
