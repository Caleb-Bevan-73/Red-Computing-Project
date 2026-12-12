// Loads only the approved, read-only policy bundled with the app. No network request is involved.
// Represent the complete approved policy as metadata and ordered sections.
// The only reading source is the bundled JSON; opening the public website is a separate action.

import Foundation

nonisolated struct PrivacyPolicy: Decodable, Equatable, Sendable {
    // Approval marker checked by decoding; only FINAL content is accepted for native reading.
    let status: String
    // Approved policy or section heading, displayed verbatim in the reader.
    let title: String
    // Approved policy effective date; the reader displays this exact content rather than generating a date.
    let effectiveDate: String
    // Approved public publisher wording retained with the policy metadata.
    let publisher: String
    // Approved public address used by the reader’s system mailto action.
    let email: String
    // Ordered sections supplied by the content or presentation model.
    let sections: [Section]

    struct Section: Decodable, Equatable, Sendable {
        // Approved policy or section heading, displayed verbatim in the reader.
        let title: String
        // Ordered paragraph values supplied for native reading presentation.
        let paragraphs: [String]
    }

    enum LoadingError: Error, Equatable { case missingResource, invalidContent }

    // Keep the destination independent of resource decoding so it remains available on failure.
    static let websiteURL = URL(string: "https://caleb-bevan-73.github.io/Red-Computing-Project/privacy.html")

    // Read the single policy JSON from the app bundle; website availability does not participate in this
    // read.
    static func load(bundle: Bundle = .main) throws -> Self {
        guard let url = bundle.url(forResource: "PrivacyPolicy", withExtension: "json") else {
            throw LoadingError.missingResource
        }
        return try decode(Data(contentsOf: url))
    }

    // Decode and structurally validate FINAL content without rewriting approved paragraphs or legal
    // metadata.
    static func decode(_ data: Data) throws -> Self {
        let policy = try JSONDecoder().decode(Self.self, from: data)
        // Reject incomplete content and resources that are not marked FINAL.
        // Release checks separately compare every value with the approved source, without rewriting it.
        let metadata = [policy.title, policy.effectiveDate, policy.publisher, policy.email]
        guard policy.status == "FINAL", metadata.allSatisfy(hasText), !policy.sections.isEmpty,
              Set(policy.sections.map(\.title)).count == policy.sections.count,
              policy.sections.allSatisfy({ section in
                  hasText(section.title) && !section.paragraphs.isEmpty && section.paragraphs.allSatisfy(hasText)
              }), policy.contactURL != nil else {
            throw LoadingError.invalidContent
        }
        return policy
    }

    // System email destination derived from the approved public contact address.
    var contactURL: URL? {
        // URLComponents safely encodes the approved address; this delegates email to the system.
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = email
        return components.url
    }

    // Use trimming only to validate presence; the stored and displayed approved text is never replaced by
    // this check.
    private static func hasText(_ value: String) -> Bool {
        !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
