import Foundation

struct ArticleDetailViewModel {
    let article: GuideArticle
    let paragraphs: [String]
    let relatedArticles: [GuideArticle]
    let sourceURL: URL?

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
