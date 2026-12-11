// Protects the approved legal content and the offline reader's loading/failure behavior.

import CryptoKit
import Foundation
import Testing
@testable import Red_Computing

@MainActor
struct PrivacyPolicyTests {
    @Test func bundledPolicyMatchesApprovedReleaseAndEveryParagraphReachesPresentation() throws {
        let url = try #require(Bundle.main.url(forResource: "PrivacyPolicy", withExtension: "json"))
        let data = try Data(contentsOf: url)
        // This approved-source fingerprint intentionally makes any legal-text revision require review.
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        #expect(digest == "2d7c910aa0ab9b6cecec5af4d84c1c68f93890eea0ae0d766cdf364e36e4d636")
        let approved = try PrivacyPolicy.decode(data)
        let reader = PrivacyPolicyViewModel()
        reader.loadIfNeeded()
        guard case let .available(policy, sections) = reader.state else {
            Issue.record("The actual app bundle must load the full final policy without a website request")
            return
        }
        #expect(policy == approved)
        #expect(sections.map(\.id) == approved.sections.map(\.title))
        #expect(sections.map { $0.paragraphs.map(\.text) } == approved.sections.map(\.paragraphs))
        #expect(reader.websiteURL?.absoluteString == "https://caleb-bevan-73.github.io/Red-Computing-Project/privacy.html")
        #expect(policy.contactURL?.absoluteString == "mailto:" + approved.email)
        reader.loadIfNeeded { throw PrivacyPolicy.LoadingError.missingResource }
        #expect(reader.state == .available(policy, sections), "A repeated appearance must preserve the loaded reading snapshot")
    }

    @Test func missingResourceAndMalformedContentHaveAnExplicitFallback() throws {
        // Foundation's bundle contains no app policy. Exercise the real missing-resource path.
        let missingBundle = Bundle(for: NSObject.self)
        #expect(throws: PrivacyPolicy.LoadingError.missingResource) {
            try PrivacyPolicy.load(bundle: missingBundle)
        }
        let reader = PrivacyPolicyViewModel()
        reader.loadIfNeeded { try PrivacyPolicy.load(bundle: missingBundle) }
        #expect(reader.state == .unavailable)
        #expect(reader.websiteURL?.scheme == "https")
        #expect(reader.websiteURL?.absoluteString == "https://caleb-bevan-73.github.io/Red-Computing-Project/privacy.html")

        #expect(throws: (any Error).self) { try PrivacyPolicy.decode(Data("not JSON".utf8)) }
        let url = try #require(Bundle.main.url(forResource: "PrivacyPolicy", withExtension: "json"))
        let data = try Data(contentsOf: url)
        var document = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        document["status"] = "DRAFT"
        let draft = try JSONSerialization.data(withJSONObject: document)
        #expect(throws: PrivacyPolicy.LoadingError.invalidContent) { try PrivacyPolicy.decode(draft) }
        document["status"] = "FINAL"
        document["sections"] = [["title": "Incomplete section", "paragraphs": ["  "]]]
        let incomplete = try JSONSerialization.data(withJSONObject: document)
        #expect(throws: PrivacyPolicy.LoadingError.invalidContent) { try PrivacyPolicy.decode(incomplete) }
        let malformedReader = PrivacyPolicyViewModel()
        malformedReader.loadIfNeeded { try PrivacyPolicy.decode(incomplete) }
        #expect(malformedReader.state == .unavailable)
    }
}
