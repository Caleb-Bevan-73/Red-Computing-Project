// Prepares article paragraphs and resolves related articles by stable identifier.
// Prepare an article's paragraphs, related reading, sources, and linked terms for display.
// This presentation layer resolves content once rather than rebuilding the reading data in view layout.

import Foundation

struct ArticleDetailViewModel {
    let article: GuideArticle
    // Ordered paragraph values supplied for native reading presentation.
    let paragraphs: [String]
    let relatedArticles: [GuideArticle]
    // Citation or source destination retained with the record; reading a local value does not fetch it.
    let sourceURL: URL?
    let linkedParagraphs: [GuideText]

    // Resolve a requested article against the actual library rather than silently substituting another
    // article.
    /// Resolves a destination by stable article ID; a missing guide stays missing rather than selecting a substitute.
    static func resolve(_ destination: GuideDestination, library: [GuideArticle] = GuideArticle.library) -> GuideArticle? {
        library.first { $0.id == destination.id }
    }

    // Prepare the supplied article or topic into display data, preserving its ordered reading content and
    // destinations.
    init(article: GuideArticle) {
        self.init(article: article, library: GuideArticle.library)
    }

    // Prepare the supplied article or topic into display data, preserving its ordered reading content and
    // destinations.
    init(article: GuideArticle, library: [GuideArticle]) {
        self.article = article
        // Prepare a fixed reading snapshot once. Paragraph boundaries come from the
        // article's blank lines, and related links exclude the article already being read.
        paragraphs = article.body.components(separatedBy: "\n\n")
        // Paragraph identity includes its article plus position in this immutable snapshot.
        // Preparing attributed links here keeps glossary parsing outside repeated view rendering.
        linkedParagraphs = paragraphs.enumerated().map { index, text in
            GuideText(id: article.id + "-paragraph-" + String(index),
                      content: GuideGlossary.linkedText(text, excluding: article.id))
        }
        // Related reading stays within the same authored category and is bounded to
        // four entries, preserving source order without rendering the entire expanded library.
        relatedArticles = Array(library.filter { $0.id != article.id && $0.category == article.category }.prefix(4))
        sourceURL = URL(string: article.source)
    }
}

struct LearningTopicViewModel {
    // Text used as the visible title or control label for this value.
    let title: String
    let subsections: [GuideTopic]

    // Prepare the supplied article or topic into display data, preserving its ordered reading content and
    // destinations.
    init(topic: GuideTopic) {
        title = topic.id
        var names: [String] = []
        // Keep subsection headings in first-appearance order, with article order intact
        // inside each section. Dictionary key order would not express this editorial sequence.
        for article in topic.articles where !names.contains(article.subsection) {
            names.append(article.subsection)
        }
        subsections = names.map { name in
            GuideTopic(id: name, articles: topic.articles.filter { $0.subsection == name })
        }
    }
}
