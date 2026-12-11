// Loads only the approved, read-only policy bundled with the app. No network request is involved.

import Foundation

nonisolated struct PrivacyPolicy: Decodable, Equatable, Sendable {
    let status: String
    let title: String
    let effectiveDate: String
    let publisher: String
    let email: String
    let sections: [Section]

    struct Section: Decodable, Equatable, Sendable {
        let title: String
        let paragraphs: [String]
    }

    enum LoadingError: Error, Equatable { case missingResource, invalidContent }

    // Keep the destination independent of resource decoding so it remains available on failure.
    static let websiteURL = URL(string: "https://caleb-bevan-73.github.io/Red-Computing-Project/privacy.html")

    static func load(bundle: Bundle = .main) throws -> Self {
        guard let url = bundle.url(forResource: "PrivacyPolicy", withExtension: "json") else {
            throw LoadingError.missingResource
        }
        return try decode(Data(contentsOf: url))
    }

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

    var contactURL: URL? {
        // URLComponents safely encodes the approved address; this delegates email to the system.
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = email
        return components.url
    }

    private static func hasText(_ value: String) -> Bool {
        !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
