// Owns the native reader's loading state and a fixed, ordered presentation snapshot.
// Own one reader's loading outcome and ordered, immutable presentation snapshot.
// Resource decoding stays in the model; the native view renders these values without embedding legal text.

import Foundation
import Observation

// Observation makes properties read by a view participate in its automatic UI updates.
@MainActor
@Observable
final class PrivacyPolicyViewModel {
    enum State: Equatable {
        case loading
        case available(PrivacyPolicy, [ReadingSection])
        case unavailable
    }

    struct ReadingSection: Identifiable, Equatable {
        // Identifies this value within its owning collection or stored snapshot.
        let id: String
        // Ordered paragraph values supplied for native reading presentation.
        let paragraphs: [Paragraph]
    }

    struct Paragraph: Identifiable, Equatable {
        // Identifies this value within its owning collection or stored snapshot.
        let id: Int
        let text: String
    }

    // Current presentation phase, including explicit loading or unavailable outcomes.
    private(set) var state: State = .loading
    // Public website destination kept available independently of successfully decoded reading content.
    let websiteURL = PrivacyPolicy.websiteURL

    // Load once for this reader, then preserve either the complete ordered snapshot or an explicit
    // unavailable state.
    func loadIfNeeded(using load: () throws -> PrivacyPolicy = { try PrivacyPolicy.load() }) {
        guard state == .loading else { return }
        do {
            let policy = try load()
            let sections = policy.sections.map { section in
                ReadingSection(id: section.title, paragraphs: section.paragraphs.enumerated().map { index, text in
                    // Positions identify paragraphs only within this immutable section snapshot.
                    // The reader never filters, edits, reorders, or remotely refreshes these paragraphs.
                    Paragraph(id: index, text: text)
                })
            }
            state = .available(policy, sections)
        } catch {
            // Do not expose decoding errors or local bundle paths in the interface.
            state = .unavailable
        }
    }
}
