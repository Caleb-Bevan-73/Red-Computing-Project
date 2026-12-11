import Foundation
import Testing
@testable import Red_Computing

/// Checks authored link coverage, Unicode/phrase matching, bounded reading, and navigation rejection.
@MainActor
struct LearningLibraryTests {
    @Test func stableDestinationsAndEveryTermHasAnIndividualPage() throws {
        let library = GuideArticle.library
        #expect(Set(library.map(\.id)).count == library.count)
        let ids = Set(library.map(\.id))
        for (id, aliases) in GuideTerms.aliases {
            #expect(ids.contains(id))
            #expect(!aliases.isEmpty)
            for alias in aliases {
                let text = GuideGlossary.linkedText(alias)
                let links = text.runs.compactMap(\.link)
                #expect(links.count == 1, "Unlinked or overlapping term: \(alias)")
                #expect(links.first.flatMap { GuideGlossary.destination(for: $0)?.id } == id)
            }
        }
        #expect(GuideGlossary.destination(for: try #require(URL(string: "red-guide://article/removed"))) == nil)
        #expect(GuideGlossary.destination(for: try #require(URL(string: "https://article/cpu-basics"))) == nil)
    }

    @Test func longestTermsWordBoundariesUnicodeAndRepeatedLinks() {
        let text = GuideGlossary.linkedText("Tandem OLED, QD-OLED, GPU; gpu. programming dramatic.")
        #expect(String(text.characters) == "Tandem OLED, QD-OLED, GPU; gpu. programming dramatic.")
        #expect(text.runs.compactMap(\.link).map(\.lastPathComponent) == ["tandem-oled", "qd-oled", "gpu-basics", "gpu-basics"])
        let own = GuideGlossary.linkedText("CPU and RAM", excluding: "cpu-basics")
        #expect(own.runs.compactMap(\.link).map(\.lastPathComponent) == ["ram-basics"])
        // The emoji occupies multiple UTF-16 code units. This catches range conversions
        // that happen to work for ASCII but would attach links at the wrong Swift String indices.
        let unicode = GuideGlossary.linkedText("🖥 CPU — café OLED")
        #expect(unicode.runs.compactMap(\.link).count == 2)
    }

    @Test func topicsAreCompactCompleteAndSearchReachesAllProse() {
        let model = KnowledgeViewModel()
        #expect(model.topics.count == 11)
        #expect(model.topics.flatMap(\.articles).count == GuideArticle.library.count)
        #expect(Set(model.topics.flatMap(\.articles).map(\.id)).count == GuideArticle.library.count)
        for name in ["Buying parts new", "Buying parts used", "CPUs", "GPUs", "RAM", "Cases", "Motherboards", "Peripherals and displays"] {
            #expect(model.topics.contains { $0.id == name })
        }
        model.query = "Tandem"
        #expect(model.isSearching)
        #expect(model.articles.contains { $0.id == "tandem-oled" })
        model.query = "Micro Center"
        #expect(model.articles.contains { $0.id == "buy-new" })
        model.query = "sold listings"
        #expect(model.articles.contains { $0.id == "sold-listings" })
        let topic = model.topics.first
        if let topic {
            let contents = LearningTopicViewModel(topic: topic)
            #expect(contents.subsections.flatMap(\.articles).count == topic.articles.count)
        }
    }

    @Test func articleRelatedReadingIsBoundedAndInternalRouterRejectsUnknownURLs() throws {
        for article in GuideArticle.library {
            let detail = ArticleDetailViewModel(article: article)
            #expect(detail.relatedArticles.count <= 4)
            #expect(detail.relatedArticles.allSatisfy { $0.id != article.id && $0.category == article.category })
            #expect(detail.linkedParagraphs.count == detail.paragraphs.count)
        }
        let router = InlineGuideViewModel()
        #expect(router.open(try #require(URL(string: "red-guide://article/cpu-basics"))))
        #expect(router.destination?.id == "cpu-basics")
        router.destination = nil
        #expect(!router.open(try #require(URL(string: "red-guide://article/missing"))))
        #expect(router.destination == nil)
    }
}
