// Checks presentation models for article content and contextual part resources.

import Foundation
import Testing
@testable import Red_Computing

@MainActor
struct ViewModelTests {
    @Test func comparisonKeepsGPUStateWhenSwitchingCategories() {
        let model = ComparisonViewModel()
        #expect(model.comparisonKinds == [.cpu, .gpu])
        model.gpuComparison.resolution = "4K"
        model.gpuComparison.selectedGPU = "amd-radeon-rx-7800-xt"
        model.gpuComparison.query = "RX"
        model.kind = .cpu
        #expect(model.parts.count == 2 && model.parts.allSatisfy { $0.kind == .cpu })
        model.kind = .gpu
        #expect(model.parts.count == 2 && model.parts.allSatisfy { $0.kind == .gpu })
        #expect(model.gpuComparison.resolution == "4K")
        #expect(model.gpuComparison.selectedGPU == "amd-radeon-rx-7800-xt")
        #expect(model.gpuComparison.query == "RX")
    }

    @Test func knowledgeSearchAndArticleNavigationRemainConsistent() {
        let model = KnowledgeViewModel()
        model.query = "DDR5"
        #expect(model.articles.map(\.id) == ["compatibility"])
        model.query = "no-matching-article"
        #expect(model.articles.isEmpty)
        model.query = ""
        #expect(model.articles.count == GuideArticle.library.count)
        let detail = ArticleDetailViewModel(article: .compatibility)
        #expect(detail.paragraphs.joined(separator: "\n\n") == detail.article.body)
        #expect(detail.paragraphs.count == 2)
        #expect(detail.sourceURL?.absoluteString == GuideArticle.compatibility.source)
        #expect(!detail.relatedArticles.contains { $0.id == detail.article.id })
        #expect(detail.relatedArticles.count == GuideArticle.library.count - 1)
    }

    @Test func componentResourcesPreserveManufacturerAndGuideDestinations() {
        for part in ComponentCatalog.parts {
            let model = PartResourceViewModel(part: part)
            #expect(model.part == part)
            #expect(model.guideArticle.id == (part.kind == .gpu ? "features" : "compatibility"))
            if case .motherboard(let specs) = part.specifications {
                #expect(model.cpuSupportURL?.absoluteString == specs.cpuSupportURL)
            } else {
                #expect(model.cpuSupportURL == nil)
            }
        }
    }
}
