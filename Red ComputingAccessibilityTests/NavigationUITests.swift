// Exercises tab and guide navigation while checking that build editing state is preserved.

import XCTest
import XCUIAutomation

@MainActor
final class NavigationUITests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "com.red-apps.red-computing")
    private var usesDisposableDevice = false

    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipUnless((ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] ?? "").contains("Red Computing Accessibility "),
                          "Disposable simulators only.")
        usesDisposableDevice = true
        XCUIDevice.shared.orientation = .portrait
        app.launchEnvironment["RED_COMPUTING_TEST_WORKSPACE"] = UUID().uuidString
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
    }

    override func tearDownWithError() throws {
        guard usesDisposableDevice else { return }
        app.terminate()
        XCUIDevice.shared.orientation = .portrait
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func reveal(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 8), "Missing \(element)")
        if element.identifier == "buildSectionJump" {
            let window = app.windows.firstMatch.frame
            print("NAVIGATION_PINNED_MENU app=\(app.frame) window=\(window) frame=\(element.frame) hittable=\(element.isHittable)")
            if !element.isHittable || !window.contains(element.frame) { capture("Pinned menu geometry") }
            XCTAssertTrue(element.isHittable)
            XCTAssertTrue(window.contains(element.frame))
            return
        }
        for _ in 0..<35 {
            let screen = app.windows.firstMatch.frame
            let scroll = app.scrollViews.allElementsBoundByIndex
                .max { $0.frame.intersection(screen).height < $1.frame.intersection(screen).height }
            var viewport = (scroll?.frame ?? screen).intersection(screen)
            if let bar = app.navigationBars.allElementsBoundByIndex.first(where: { $0.isHittable }) {
                let top = max(viewport.minY, bar.frame.maxY)
                viewport = CGRect(x: viewport.minX, y: top, width: viewport.width, height: max(0, viewport.maxY - top))
            }
            let jump = app.buttons["buildSectionJump"]
            if jump.exists && jump.isHittable {
                let top = max(viewport.minY, jump.frame.maxY)
                viewport = CGRect(x: viewport.minX, y: top, width: viewport.width, height: max(0, viewport.maxY - top))
            }
            if let tabs = app.tabBars.allElementsBoundByIndex.first(where: { $0.isHittable }) {
                viewport.size.height = max(0, min(viewport.maxY, tabs.frame.minY) - viewport.minY)
            }
            let keyboard = app.keyboards.firstMatch
            if keyboard.exists && keyboard.frame.intersects(screen) {
                viewport.size.height = max(0, min(viewport.maxY, keyboard.frame.minY) - viewport.minY)
            }
            if element.isHittable && viewport.contains(element.frame) { return }
            // Naming actions are in a native safe-area footer, outside the scroller.
            if ["cancelBuildName", "submitBuildName"].contains(element.identifier),
               element.isHittable, screen.contains(element.frame),
               !keyboard.exists || element.frame.maxY <= keyboard.frame.minY { return }
            guard viewport.height > 60 else { break }
            let dy = min(max(viewport.midY - element.frame.midY, -viewport.height * 0.55), viewport.height * 0.55)
            let start = app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: viewport.minX + 12, dy: viewport.midY - dy / 2))
            start.press(forDuration: 0.01, thenDragTo: start.withOffset(CGVector(dx: 0, dy: dy)),
                        withVelocity: .slow, thenHoldForDuration: 0.1)
        }
        capture("Unreachable " + element.label)
        print(app.debugDescription)
        XCTFail("Could not expose " + element.label)
    }

    private func tap(_ name: String) {
        let button = app.buttons[name].firstMatch
        reveal(button)
        button.tap()
    }

    private func tab(_ name: String) {
        let button = app.buttons[name].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        XCTAssertTrue(button.isHittable)
        button.tap()
    }

    private func jump(_ title: String) {
        tap("buildSectionJump")
        app.buttons[title].firstMatch.tap()
    }

    private func article(_ title: String) {
        // Restrict to content links: a native Back label can name this same
        // article when revisiting it through a meaningful related-guide cycle.
        let button = app.scrollViews.buttons.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
        if app.navigationBars["Learn"].exists && !button.exists {
            let search = app.descendants(matching: .any)["articleSearchField"].firstMatch
            reveal(search)
            search.tap()
            search.typeText(title)
            tap("articleSearchFieldKeyboardDone")
        }
        reveal(button)
        button.tap()
        XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 5))
    }

    private func back() {
        let button = app.navigationBars.buttons.element(boundBy: 0)
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        button.tap()
    }

    private func cancelProtectedSwitch() {
        let save = app.buttons["Save and Continue"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        if app.buttons["Cancel"].exists { app.buttons["Cancel"].tap() }
        else {
            let dismiss = app.otherElements["PopoverDismissRegion"]
            XCTAssertTrue(dismiss.exists, "Native popover must expose outside cancellation")
            dismiss.tap()
        }
        XCTAssertTrue(save.waitForNonExistence(timeout: 5))
    }

    private func chooseCPU() {
        jump("Components")
        tap("Choose Processor")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Ryzen 5 7600")).firstMatch.tap()
    }

    func testGPUIndexLearningCatalogAndCanonicalShortcut() {
        app.launch()
        tab("Compare")
        capture("Merged comparison overview")
        let index = app.staticTexts["Average relative performance · RTX 4060 = 100 · not FPS"]
        reveal(index)
        XCTAssertTrue(index.isHittable)
        capture("Merged comparison relative index")
        let learning = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Learn why.")).firstMatch
        reveal(learning)
        learning.tap()
        XCTAssertTrue(app.navigationBars["Learn about GPUs"].waitForExistence(timeout: 5))
        capture("Merged GPU learning")
        tap("Browse the GPU catalog")
        XCTAssertTrue(app.navigationBars["GPU catalog"].waitForExistence(timeout: 5))
        tab("My Builds")
        jump("Resources")
        tap("openCompareTab")
        XCTAssertTrue(app.navigationBars["Compare"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Resolution: 1440p"].isHittable)
        XCTAssertFalse(app.navigationBars["GPU catalog"].exists)
        capture("Index and nested GPU routes return to canonical comparison")
    }

    func testCompareShortcutRetainsControlsAndDirtyBuildContext() {
        app.launch()
        chooseCPU()
        tab("Compare")
        tap("Resolution: 1440p")
        app.buttons["4K"].firstMatch.tap()
        tap("Highlight GPU: GeForce RTX 4070 SUPER")
        app.tapComparisonMenuOption("GeForce RTX 4090")
        article("Read a rasterization chart")
        tab("My Builds")
        XCTAssertTrue(app.buttons["Ryzen 5 7600"].firstMatch.exists)
        jump("Resources")
        tap("openCompareTab")
        XCTAssertTrue(app.navigationBars["Compare"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Resolution: 4K"].isHittable, "Explicit shortcut reveals retained controls")
        XCTAssertTrue(app.buttons["Highlight GPU: GeForce RTX 4090"].isHittable)
        capture("Compare shortcut reveals retained controls")
        tab("My Builds")
        XCTAssertTrue(app.buttons["openCompareTab"].isHittable, "Originating scroll position should remain")
        XCTAssertFalse(app.buttons["Save and Continue"].exists)
        jump("Saved Builds")
        XCTAssertTrue(app.staticTexts["draftPersistenceStatus"].label.contains("not saved to a named build"))
        jump("Components")
        XCTAssertTrue(app.buttons["Ryzen 5 7600"].exists)
        tap("Browse CPU options and compatibility")
        tab("Learn")
        tab("My Builds")
        XCTAssertTrue(app.navigationBars["Processor"].exists, "Ordinary tab switches preserve native path")
        capture("Canonical Compare and retained editor")
    }

    func testContextualGuideRelatedHistoryAndSwipeBackPreserveBrowserQuery() {
        app.launch()
        jump("Components")
        tap("Browse CPU options and compatibility")
        let input = app.descendants(matching: .any)["componentSearchField"].firstMatch
        reveal(input); input.tap(); input.typeText("Ryzen")
        tap("componentSearchFieldKeyboardDone")
        let guide = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "for Ryzen 5 7600")).allElementsBoundByIndex
            .first { $0.label.contains("guide") || $0.label.contains("platform") }
        guard let guide else { XCTFail("Missing contextual component guide"); return }
        reveal(guide); guide.tap()
        XCTAssertTrue(app.navigationBars["Start with the platform"].waitForExistence(timeout: 5))
        article("Before you order")
        article("Start with the platform")
        back()
        XCTAssertTrue(app.navigationBars["Before you order"].exists)
        back()
        XCTAssertTrue(app.navigationBars["Start with the platform"].exists)
        // Exercise the native edge gesture rather than installing a custom Back action.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.005, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)))
        XCTAssertTrue(app.navigationBars["Processor"].waitForExistence(timeout: 5))
        XCTAssertEqual(input.value as? String, "Ryzen")
        back()
        XCTAssertTrue(app.navigationBars["My Builds"].exists)
        capture("Contextual native return")
    }

    func testLearnQueryAndArticlePathSurviveTabs() {
        app.launch()
        tab("Learn")
        let input = app.descendants(matching: .any)["articleSearchField"].firstMatch
        reveal(input); input.tap(); input.typeText("Start with the platform")
        tap("articleSearchFieldKeyboardDone")
        article("Start with the platform")
        tab("Compare")
        tab("Learn")
        XCTAssertTrue(app.navigationBars["Start with the platform"].exists)
        back()
        XCTAssertEqual(input.value as? String, "Start with the platform")
        XCTAssertEqual(app.staticTexts["articleSearchCount"].label, "Results: 2 of 73 articles")
        XCTAssertEqual(app.navigationBars.buttons["Getting Started"].label, "Getting Started")
        capture("Learn query retained")
    }

    func testSectionJumpsLargestTextAndLandscapeExposeHeadings() {
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        for (title, id) in [("Saved Builds", "buildSection-savedBuilds"), ("Components", "coreComponentsHeading"),
                            ("Compatibility", "buildSection-compatibility"), ("Resources", "buildSection-resources")] {
            jump(title)
            let heading = app.descendants(matching: .any)[id].firstMatch
            XCTAssertTrue(heading.waitForExistence(timeout: 5))
            XCTAssertEqual(heading.label, title)
            XCTAssertTrue(heading.isHittable)
            XCTAssertGreaterThanOrEqual(heading.frame.minY, app.buttons["buildSectionJump"].frame.maxY - 2)
            XCTAssertTrue(app.windows.firstMatch.frame.contains(heading.frame))
            capture("Largest text section " + title)
        }
        XCUIDevice.shared.orientation = .landscapeLeft
        jump("Components")
        XCTAssertGreaterThan(app.windows.firstMatch.frame.width, app.windows.firstMatch.frame.height, "App must actually lay out in landscape")
        XCTAssertTrue(app.staticTexts["coreComponentsHeading"].isHittable)
        capture("Landscape section navigation")
    }

    func testNewOpenCancelNamingAndDismissalPreserveWork() {
        app.launch()
        chooseCPU()
        jump("Saved Builds")
        tap("Save")
        let input = app.descendants(matching: .any)["buildNameField"].firstMatch
        XCTAssertTrue(input.waitForExistence(timeout: 5)); input.tap(); input.typeText("Navigation Snapshot")
        tap("submitBuildName")
        XCTAssertTrue(input.waitForNonExistence(timeout: 5))
        jump("Components")
        tap("Ryzen 5 7600")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Core i5-14600K")).firstMatch.tap()
        jump("Saved Builds")
        tap("Open saved build Navigation Snapshot")
        cancelProtectedSwitch()
        jump("Components")
        XCTAssertTrue(app.buttons["Core i5-14600K"].exists)
        jump("Saved Builds")
        tap("New Build"); cancelProtectedSwitch()
        tap("Save as New")
        tap("cancelBuildName")
        tap("Save as New")
        let bar = app.navigationBars["Save Build"]
        XCTAssertTrue(bar.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["cancelBuildName"].isEnabled, "Naming must be idle before native dismissal")
        // A swipe confined to the short navigation bar may not cross the
        // native sheet's dismissal threshold. Drag its header through the window.
        bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1))
            .press(forDuration: 0.05,
                   thenDragTo: app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)),
                   withVelocity: .slow, thenHoldForDuration: 0.2)
        XCTAssertTrue(bar.waitForNonExistence(timeout: 5), "Native sheet dismissal must cancel naming")
        jump("Components")
        XCTAssertTrue(app.buttons["Core i5-14600K"].exists)
        capture("Canceled replacement retains draft")
    }

    func testLargestTextGuideTitleAndExternalLabel() {
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        tab("Learn")
        article("Start with the platform")
        let title = app.scrollViews.staticTexts["Start with the platform"].firstMatch
        reveal(title)
        XCTAssertTrue(app.windows.firstMatch.frame.contains(title.frame))
        capture("Largest text specific guide title")
        let source = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", "Intel platform compatibility (External)")).firstMatch
        reveal(source)
        XCTAssertTrue(source.isHittable)
        capture("Largest text external source label")
        back()
        XCTAssertTrue(app.navigationBars["Learn"].exists)
    }

    func testKeyboardVisibleNamingActions() {
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        jump("Saved Builds"); tap("Save")
        let input = app.descendants(matching: .any)["buildNameField"].firstMatch
        XCTAssertTrue(input.waitForExistence(timeout: 5)); input.tap()
        input.typeText("Visible Keyboard Navigation")
        XCTAssertEqual(input.value as? String, "Visible Keyboard Navigation")
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        // Existence can precede the native keyboard presentation animation.
        // Wait for a hit point, then independently verify actual visible area below.
        let keyboardReady = keyboard.wait(for: \.isHittable, toEqual: true, timeout: 5)
        if !keyboardReady {
            capture("Software keyboard unavailable")
            let hierarchy = XCTAttachment(string: app.debugDescription)
            hierarchy.name = "Keyboard readiness hierarchy"
            hierarchy.lifetime = .keepAlways
            add(hierarchy)
        }
        XCTAssertTrue(keyboardReady, "Enable the software keyboard on the disposable simulator; text delivery alone is insufficient.")
        let visible = keyboard.frame.intersection(app.windows.firstMatch.frame)
        XCTAssertGreaterThan(visible.height, 100, "A focused field alone is not proof of a visible keyboard")
        XCTAssertGreaterThan(visible.width, 100)
        for id in ["cancelBuildName", "submitBuildName"] {
            let action = app.buttons[id]
            XCTAssertTrue(action.isHittable)
            XCTAssertLessThanOrEqual(action.frame.maxY, keyboard.frame.minY)
        }
        capture("Keyboard visible naming actions")
        tap("cancelBuildName")
        XCTAssertTrue(app.navigationBars["Save Build"].waitForNonExistence(timeout: 5),
                      "Cancel must dismiss naming after the native keyboard and sheet transition.")
    }
}
