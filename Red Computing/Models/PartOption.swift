// Summarizes a candidate's compatibility findings for display and selection decisions.
// Pair a product with the compatibility checks for the current build context.
// Selection availability follows known incompatibility rather than guessing about unknown evidence.

import Foundation

struct PartOption: Identifiable {
    let part: Part
    // Prepared compatibility findings supplied to this option or view.
    let checks: [CompatibilityCheck]
    // Identifies this value within its owning collection or stored snapshot.
    var id: String { part.id }
    var canSelect: Bool { !checks.contains { $0.status == .incompatible } }
    // This is presentation precedence, not averaging: a hard conflict wins, then
    // unknown evidence, then conditional requirements. Selection blocks hard conflicts only.
    var status: CompatibilityStatus {
        if !canSelect { return .incompatible }
        if checks.contains(where: { $0.status == .unknown }) { return .unknown }
        if checks.contains(where: { $0.status == .conditional }) { return .conditional }
        return .compatible
    }
}
