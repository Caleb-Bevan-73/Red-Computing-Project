// Resolves whole technical terms to stable in-app destinations, without substring links.
// Turn approved glossary phrases into internal destinations within guide text.
// Keep the displayed prose intact while adding only recognized navigation links.

import Foundation

struct GuideText: Identifiable {
    // Identifies this value within its owning collection or stored snapshot.
    let id: String
    let content: AttributedString
}

enum GuideGlossary {
    private static let destinations: [String: String] = Dictionary(
        GuideTerms.aliases.flatMap { id, terms in terms.map { ($0.lowercased(), id) } },
        uniquingKeysWith: { first, _ in first })
    // Aliases are literal authored text. Escape punctuation before joining them
    // as regex alternatives, so terms cannot accidentally become regex operators.
    private static let expression: NSRegularExpression? = {
        // Try longer aliases first, so Tandem OLED is one link rather than the shorter
        // OLED match inside it. A lexical tie-break makes equal-length alternatives predictable.
        let terms = destinations.keys.sorted {
            $0.count == $1.count ? $0 < $1 : $0.count > $1.count
        }.map(NSRegularExpression.escapedPattern(for:))
        // The lookarounds reject adjacent Unicode letters, numbers, and underscores.
        // This keeps an alias from linking inside another identifier while allowing punctuation.
        return try? NSRegularExpression(pattern: "(?<![\\p{L}\\p{N}_])(?:" + terms.joined(separator: "|") + ")(?![\\p{L}\\p{N}_])", options: [.caseInsensitive])
    }()

    // Accept only recognized internal guide identifiers; a URL-shaped string alone is not a valid article
    // route.
    static func destination(for url: URL, library: [GuideArticle] = GuideArticle.library) -> GuideDestination? {
        // Accept only the internal article-link shape and an existing library ID.
        // An unknown destination must not be treated as an external URL or a different guide.
        guard url.scheme == "red-guide", url.host == "article", url.query == nil, url.fragment == nil else { return nil }
        let id = url.lastPathComponent
        guard library.contains(where: { $0.id == id }) else { return nil }
        return GuideDestination(id: id)
    }

    // Find approved glossary phrases and apply internal links without replacing the original visible prose.
    static func linkedText(_ text: String, excluding articleID: String? = nil) -> AttributedString {
        var result = AttributedString(text)
        guard let expression else { return result }
        // Foundation regex ranges use UTF-16 coordinates. Convert through this exact
        // String and then its AttributedString; integer character offsets would break with emoji.
        for match in expression.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let range = Range(match.range, in: text),
                  let id = destinations[String(text[range]).lowercased()], id != articleID,
                  let url = URL(string: "red-guide://article/" + id),
                  let attributedRange = Range(range, in: result) else { continue }
            // Set link attributes without replacing any characters. The guard skips links
            // to the current article so a definition does not navigate back to itself.
            result[attributedRange].link = url
        }
        return result
    }
}

struct GuideTopic: Identifiable {
    // Identifies this value within its owning collection or stored snapshot.
    let id: String
    let articles: [GuideArticle]
}
