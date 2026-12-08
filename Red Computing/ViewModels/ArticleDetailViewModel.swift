// Prepares article paragraphs and resolves related articles by stable identifier.

import Foundation

struct ArticleDetailViewModel {
    let article: GuideArticle
    let paragraphs: [String]
    let relatedArticles: [GuideArticle]
    let sourceURL: URL?

    /// Resolves a destination by stable article ID; a missing guide stays missing rather than selecting a substitute.
    static func resolve(_ destination: GuideDestination, library: [GuideArticle] = GuideArticle.library) -> GuideArticle? {
        library.first { $0.id == destination.id }
    }

    init(article: GuideArticle) {
        self.init(article: article, library: GuideArticle.library)
    }

    init(article: GuideArticle, library: [GuideArticle]) {
        self.article = article
        // Prepare a fixed reading snapshot once. Paragraph boundaries come from the
        // article's blank lines, and related links exclude the article already being read.
        paragraphs = article.body.components(separatedBy: "\n\n")
        relatedArticles = library.filter { $0.id != article.id }
        sourceURL = URL(string: article.source)
    }
}
