// Checks destination coordination and preservation of editor state during navigation.
// Reading these checks: NavigationTests keeps its fixtures and expected outcomes together.
// Each case sets up its own scenario, performs the operation, then asserts the promised behavior.

import Foundation
import Testing
import UIKit
@testable import Red_Computing

@MainActor
struct NavigationTests {
    // Verify the scenario: navigation Symbols Resolve In Supported Runtime.
    @Test func navigationSymbolsResolveInSupportedRuntime() {
        let symbols = BuildSection.allCases.map(\.symbol) +
            ["pc", "chart.bar.xaxis", "books.vertical", "list.bullet", "arrow.up.right.square",
             "book.closed", "checkmark", "doc.on.doc", "plus", "doc.badge.plus", "questionmark.circle"]
        for symbol in symbols { #expect(UIImage(systemName: symbol) != nil, "Missing SF Symbol: \(symbol)") }
    }

    // Verify the scenario: compare Shortcut Reveals Surface Without Changing Origin Or Controls.
    @Test func compareShortcutRevealsSurfaceWithoutChangingOriginOrControls() {
        let navigation = WorkspaceNavigationViewModel()
        let comparison = ComparisonViewModel()
        comparison.kind = .cpu
        comparison.gpuComparison.resolution = "4K"
        comparison.gpuComparison.selectedGPU = "nvidia-geforce-rtx-4090"
        comparison.gpuComparison.query = "Radeon"
        navigation.editor[presenting: .component(.cpu)] = true
        navigation.comparisonPath = [.init(id: "raster"), .init(id: "features"), .init(id: "raster")]
        // Record whether the required condition holds; a failed expectation identifies the regression.
        #expect(navigation.openCompare(presentationActive: false))
        #expect(navigation.selectedTab == .compare)
        #expect(navigation.comparisonPath.isEmpty)
        #expect(navigation.editor[presenting: .component(.cpu)])
        #expect(comparison.kind == .cpu)
        #expect(comparison.gpuComparison.resolution == "4K")
        #expect(comparison.gpuComparison.selectedGPU == "nvidia-geforce-rtx-4090")
        #expect(comparison.gpuComparison.query == "Radeon")
        #expect(navigation.openCompare(presentationActive: false))
        #expect(navigation.comparisonPath.isEmpty)
        #expect(navigation.comparisonSurfaceRequest == 2)
    }

    // Verify the scenario: active Presentation Rejects Request Without Deferred Navigation.
    @Test func activePresentationRejectsRequestWithoutDeferredNavigation() {
        let navigation = WorkspaceNavigationViewModel()
        navigation.selectedTab = .learn
        navigation.comparisonPath = [.init(id: "raster")]
        // Record whether the required condition holds; a failed expectation identifies the regression.
        #expect(!navigation.openCompare(presentationActive: true))
        #expect(navigation.selectedTab == .learn)
        #expect(navigation.comparisonSurfaceRequest == 0)
        #expect(navigation.comparisonPath == [.init(id: "raster")])
        // Ordinary tab changes never replay the rejected request or clear paths.
        navigation.selectedTab = .builds
        #expect(navigation.comparisonPath == [.init(id: "raster")])
    }

    // Verify the scenario: editor Repeated And Competing Requests Never Stack Or Replay.
    @Test func editorRepeatedAndCompetingRequestsNeverStackOrReplay() {
        var editor = BuildEditorNavigation()
        editor[presenting: .component(.cpu)] = true
        editor[presenting: .component(.cpu)] = true
        editor[presenting: .purchaseChecklist] = true
        // Record whether the required condition holds; a failed expectation identifies the regression.
        #expect(editor[presenting: .component(.cpu)])
        #expect(!editor[presenting: .purchaseChecklist])
        editor[presenting: .component(.cpu)] = false
        #expect(!editor[presenting: .purchaseChecklist])
        editor[presenting: .purchaseChecklist] = true
        editor.returnToEditor()
        #expect(!editor[presenting: .purchaseChecklist])
    }

    // Verify the scenario: guides Resolve I Ds Without Substitution And Keep Meaningful History.
    @Test func guidesResolveIDsWithoutSubstitutionAndKeepMeaningfulHistory() {
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(GuideArticle.compatibility.id == "compatibility")
        #expect(GuideArticle.raster.id == "raster")
        #expect(GuideArticle.features.id == "features")
        #expect(GuideArticle.checklist.id == "checklist")
        #expect(ArticleDetailViewModel.resolve(.init(id: "raster"), library: Array(GuideArticle.library.reversed())) == GuideArticle.raster)
        #expect(ArticleDetailViewModel.resolve(.init(id: "raster"),
            library: GuideArticle.library.filter { $0.id != "raster" }) == nil)
        #expect(ArticleDetailViewModel.resolve(.init(id: "removed")) == nil)
        #expect(ArticleDetailViewModel.resolve(.init(id: "raster"), library: []) == nil)
        for article in GuideArticle.library {
            #expect(ArticleDetailViewModel.resolve(.init(id: article.id)) == article)
            let detail = ArticleDetailViewModel(article: article)
            #expect(!detail.relatedArticles.contains { $0.id == article.id })
            #expect(detail.relatedArticles.map(\.id) == Array(GuideArticle.library.filter { $0.id != article.id && $0.category == article.category }.prefix(4)).map(\.id))
        }
        let navigation = WorkspaceNavigationViewModel()
        // A → B → A is useful history, not an immediate duplicate to truncate.
        navigation.comparisonPath = [.init(id: "raster"), .init(id: "features"), .init(id: "raster")]
        navigation.selectedTab = .learn
        navigation.selectedTab = .compare
        #expect(navigation.comparisonPath.count == 3)
    }

    // Verify the scenario: exploration And Canceled Replacement Preserve Dirty Authoritative Workspace.
    @Test func explorationAndCanceledReplacementPreserveDirtyAuthoritativeWorkspace() async {
        let store = MemoryBuildStore()
        // Exercise the workspace owner with this fixture’s dependencies instead of editing real user work.
        let workspace = MyBuildsViewModel(store: store, catalog: ComponentCatalog.parts)
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await workspace.waitForIdle()
        workspace.select("7600", for: .cpu)
        await workspace.waitForIdle()
        let configuration = workspace.configuration
        let writes = store.savedWorkspaces.count
        let navigation = WorkspaceNavigationViewModel()
        navigation.openCompare(presentationActive: false)
        navigation.selectedTab = .learn
        navigation.revealEditor()
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(workspace.configuration == configuration)
        #expect(workspace.hasUnsavedChanges)
        #expect(store.savedWorkspaces.count == writes)

        workspace.newBuild()
        workspace.saveAndContinue()
        #expect(workspace.showingNamePrompt)
        #expect(!navigation.openCompare(presentationActive: workspace.showingNamePrompt))
        workspace.cancelNaming()
        workspace.switchDialogDidDismiss()
        #expect(workspace.configuration == configuration)
        #expect(workspace.savedBuilds.isEmpty)
        workspace.saveAsNew()
        workspace.buildName = "Later save"
        workspace.submitName()
        await workspace.waitForIdle()
        #expect(workspace.configuration == configuration)
        #expect(workspace.activeBuildID != nil, "Canceled New Build must not replay after a later save")
    }

    // Verify the scenario: missing Saved ID And Failed Save Do Not Navigate Or Replace.
    @Test func missingSavedIDAndFailedSaveDoNotNavigateOrReplace() async {
        let store = MemoryBuildStore()
        // Exercise the workspace owner with this fixture’s dependencies instead of editing real user work.
        let workspace = MyBuildsViewModel(store: store, catalog: ComponentCatalog.parts)
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await workspace.waitForIdle()
        workspace.openBuild(UUID())
        await workspace.waitForIdle()
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(workspace.activeBuildID == nil)
        #expect(workspace.errorMessage != nil)
        workspace.select("7600", for: .cpu)
        await workspace.waitForIdle()
        let original = workspace.configuration
        store.failWrites = true
        workspace.newBuild()
        workspace.saveAndContinue()
        workspace.buildName = "Cannot save"
        workspace.submitName()
        await workspace.waitForIdle()
        #expect(workspace.buildOperation?.outcome == .failed)
        #expect(workspace.configuration == original)
        #expect(workspace.savedBuilds.isEmpty)
        #expect(workspace.showingNamePrompt)
        workspace.cancelNaming()
        #expect(workspace.configuration == original)
    }
}
