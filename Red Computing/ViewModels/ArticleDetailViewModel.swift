import Foundation

struct ArticleDetailViewModel {
    let article: GuideArticle
    let paragraphs: [String]
    let relatedArticles: [GuideArticle]
    let sourceURL: URL?

    static func resolve(_ destination: GuideDestination, library: [GuideArticle] = GuideArticle.library) -> GuideArticle? {
        library.first { $0.id == destination.id }
    }

    init(article: GuideArticle) {
        self.init(article: article, library: GuideArticle.library)
    }

    init(article: GuideArticle, library: [GuideArticle]) {
        self.article = article
        paragraphs = article.body.components(separatedBy: "\n\n")
        relatedArticles = library.filter { $0.id != article.id }
        sourceURL = URL(string: article.source)
    }
}
