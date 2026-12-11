// Owns the native reader's loading state and a fixed, ordered presentation snapshot.

import Foundation
import Observation

@MainActor
@Observable
final class PrivacyPolicyViewModel {
    enum State: Equatable {
        case loading
        case available(PrivacyPolicy, [ReadingSection])
        case unavailable
    }

    struct ReadingSection: Identifiable, Equatable {
        let id: String
        let paragraphs: [Paragraph]
    }

    struct Paragraph: Identifiable, Equatable {
        let id: Int
        let text: String
    }

    private(set) var state: State = .loading
    let websiteURL = PrivacyPolicy.websiteURL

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
