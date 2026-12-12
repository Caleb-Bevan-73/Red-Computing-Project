// Exercises the actual bundled CPU data and linked learning pages in isolated workspaces.
// Reading these checks: LearningCPUUITests keeps its fixtures and expected outcomes together.
// Each case sets up its own scenario, performs the operation, then asserts the promised behavior.

import XCTest
import XCUIAutomation
import UIKit

@MainActor
final class LearningCPUUITests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "com.red-apps.red-computing")
    private var usesDisposableDevice = false

    // Require the disposable-device test environment and prepare this case’s isolated launch configuration.
    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipUnless((ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] ?? "")
            .contains("Red Computing Accessibility "), "Disposable simulators only.")
        usesDisposableDevice = true
        // Configure the next test launch without editing the app’s normal scheme environment.
        app.launchEnvironment["RED_COMPUTING_TEST_WORKSPACE"] = UUID().uuidString
        // Supply arguments for the next app launch; changing this array does not reconfigure an already
        // running process.
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
    }

    // Release the test process and restore the native state specified by this suite after an approved
    // disposable run.
    override func tearDownWithError() throws {
        if usesDisposableDevice { app.terminate() }
    }

    // Use the helper’s bounded native scrolling and exposure checks before the caller interacts with this
    // target.
    private func reveal(_ element: XCUIElement, maximumGestures: Int = 30, scrollViewIdentifier: String? = nil) {
        let identifiedScrollView = scrollViewIdentifier.map { app.scrollViews[$0].firstMatch }
        if let identifiedScrollView {
            guard identifiedScrollView.waitForExistence(timeout: 8) else {
                XCTFail("The named reading viewport did not appear")
                return
            }
        }
        for _ in 0..<maximumGestures {
            // Measure exposure inside current window chrome and docked keyboard bounds.
            // The window, not an app-wide frame, defines the usable screen for this native task.
            let screen = app.windows.firstMatch.frame
            var viewport: CGRect
            if let identifiedScrollView {
                // A push briefly exposes both old and new scroll views. Resolve the
                // policy viewport by identity so a disappearing index cannot invalidate it.
                viewport = identifiedScrollView.frame.intersection(screen)
            } else {
                viewport = app.scrollViews.allElementsBoundByIndex
                    .map { $0.frame.intersection(screen) }
                    .max { $0.height < $1.height } ?? screen
            }
            for bar in app.navigationBars.allElementsBoundByIndex where bar.isHittable {
                let top = max(viewport.minY, bar.frame.maxY)
                viewport = CGRect(x: viewport.minX, y: top, width: viewport.width, height: max(0, viewport.maxY - top))
            }
            for bar in app.tabBars.allElementsBoundByIndex where bar.isHittable {
                if bar.frame.midY > screen.midY {
                    viewport.size.height = max(0, min(viewport.maxY, bar.frame.minY) - viewport.minY)
                }
            }
            let keyboard = app.keyboards.firstMatch
            if keyboard.exists && keyboard.frame.width >= screen.width * 0.9 {
                viewport.size.height = max(0, min(viewport.maxY, keyboard.frame.minY) - viewport.minY)
            }
            if element.exists {
                if element.isHittable && viewport.contains(element.frame) { return }
                // Native List rows include background padding beyond their labels.
                // Require every text label to be fully exposed and at least a
                // 44-point tap region, even when decorative padding crosses a bar.
                let labels = element.staticTexts.allElementsBoundByIndex
                let exposed = element.frame.intersection(viewport)
                if element.elementType == .button, element.isHittable, !labels.isEmpty,
                   labels.allSatisfy({ viewport.contains($0.frame) }),
                   exposed.width >= 44, exposed.height >= 44 { return }
                // A previous gesture may move a target above the viewport. Pan toward
                // its measured center instead of repeatedly swiping farther away.
                let distance = min(max(element.frame.midY - viewport.midY, -viewport.height * 0.4), viewport.height * 0.4)
                let origin = app.coordinate(withNormalizedOffset: .zero)
                let start = origin.withOffset(CGVector(dx: viewport.minX + 10, dy: viewport.midY + distance / 2))
                start.press(forDuration: 0.01,
                            thenDragTo: start.withOffset(CGVector(dx: 0, dy: -distance)),
                            withVelocity: .slow, thenHoldForDuration: 0.1)
            } else {
                app.swipeUp()
            }
        }
        // The gesture budget is bounded. Preserve the failing geometry/hierarchy instead
        // of retrying indefinitely or treating mere element existence as successful exposure.
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = "Unreachable learning control hierarchy"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
        capture("Unreachable learning control")
        XCTFail("Could not reveal " + element.description)
    }

    // Run the existing visibility checks before invoking a native tap, rather than treating a matching
    // label as sufficient.
    private func tap(_ id: String) {
        // Look up an element in the accessibility tree; a query alone does not prove that it exists or is
        // tappable.
        let element = app.buttons[id].firstMatch
        if ["Learn", "Compare", "My Builds", "buildSectionJump"].contains(id) {
            // Pinned task navigation is outside the scrolling reading viewport.
            XCTAssertTrue(element.waitForExistence(timeout: 5))
            // Require that the native element can actually receive interaction, not merely that its label
            // exists in the tree.
            XCTAssertTrue(element.isHittable)
            XCTAssertTrue(app.windows.firstMatch.frame.contains(element.frame))
        } else {
            reveal(element)
        }
        element.tap()
    }

    // Keep actual native screenshot evidence with the test result so a later failure can be inspected.
    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    // Verify the scenario: topic Subsections And Inline Term Return.
    func testTopicSubsectionsAndInlineTermReturn() {
        // Launch the installed app using the arguments and test-workspace configuration prepared for this
        // case.
        app.launch()
        tap("Learn")
        tap("learnTopic-CPUs")
        let basics = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "CPU: the processor")).firstMatch
        reveal(basics); basics.tap()
        // Wait for the expected native element before interacting, so transition timing is not mistaken for
        // readiness.
        XCTAssertTrue(app.navigationBars["CPU: the processor"].waitForExistence(timeout: 5))
        // Look up an element in the accessibility tree; a query alone does not prove that it exists or is
        // tappable.
        let link = app.links["Clock speed"].firstMatch
        reveal(link); link.tap()
        XCTAssertTrue(app.navigationBars["Clock speed and boost"].waitForExistence(timeout: 5))
        capture("CPU term opens individual clock-speed article")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["CPU: the processor"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["CPUs"].waitForExistence(timeout: 5))
    }

    // Verify the scenario: CPU Workloads SQ Lite Results And Retained Search Across Tabs.
    func testCPUWorkloadsSQLiteResultsAndRetainedSearchAcrossTabs() {
        // Launch the installed app using the arguments and test-workspace configuration prepared for this
        // case.
        app.launch()
        tap("Compare")
        tap("Component type: GPU")
        app.tapComparisonMenuOption("CPU")
        // Look up an element in the accessibility tree; a query alone does not prove that it exists or is
        // tappable.
        let count = app.staticTexts["cpuPlottedCount"]
        // Wait for the expected native element before interacting, so transition timing is not mistaken for
        // readiness.
        XCTAssertTrue(count.waitForExistence(timeout: 10))
        XCTAssertTrue(count.label.contains("29 measured inputs"))
        XCTAssertTrue(count.label.contains("estimates"))
        tap("cpuWorkload")
        app.tapComparisonMenuOption("Raw compute")
        XCTAssertTrue(app.staticTexts["cpuStudyTitle"].label.contains("Single-Threaded"))
        let search = app.descendants(matching: .any)["cpuSearchField"].firstMatch
        reveal(search); search.tap(); search.typeText("no-such-cpu-xyz")
        tap("Done Editing CPU Search")
        XCTAssertEqual(app.staticTexts["cpuRankingCount"].label, "0 matching CPU results")
        let plottedLabel = count.label
        tap("Learn"); tap("Compare")
        XCTAssertEqual(search.value as? String, "no-such-cpu-xyz")
        XCTAssertEqual(count.label, plottedLabel)
        capture("CPU raw compute retains chart scope with no ranking matches")
    }

    // Verify the scenario: CPU Reference And Canonical Compare Return.
    func testCPUReferenceAndCanonicalCompareReturn() {
        // Launch the installed app using the arguments and test-workspace configuration prepared for this
        // case.
        app.launch()
        tap("Compare")
        tap("Component type: GPU")
        app.tapComparisonMenuOption("CPU")
        // Wait for the expected native element before interacting, so transition timing is not mistaken for
        // readiness.
        XCTAssertTrue(app.staticTexts["cpuPlottedCount"].waitForExistence(timeout: 10))
        let detail = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Details and sources for")).firstMatch
        reveal(detail); detail.tap()
        XCTAssertTrue(app.navigationBars["Ryzen 7 9850X3D"].waitForExistence(timeout: 10))
        tap("Check CPU compatibility")
        XCTAssertTrue(app.navigationBars["CPU compatibility and upgrade paths"].waitForExistence(timeout: 5))
        tap("My Builds")
        tap("buildSectionJump")
        app.tapComparisonMenuOption("Resources")
        tap("openCompareTab")
        XCTAssertTrue(app.navigationBars["Compare"].waitForExistence(timeout: 5))
        // Require that the native element can actually receive interaction, not merely that its label
        // exists in the tree.
        XCTAssertTrue(app.buttons["Component type: CPU"].isHittable)
        capture("CPU reference and nested guide return to canonical comparison")
    }

    // Verify the scenario: largest Text Shopping And Panel Articles.
    func testLargestTextShoppingAndPanelArticles() {
        // Supply arguments for the next app launch; changing this array does not reconfigure an already
        // running process.
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        // Launch the installed app using the arguments and test-workspace configuration prepared for this
        // case.
        app.launch()
        tap("Learn")
        tap("learnTopic-Buying parts new")
        let article = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Buying new: where your money goes")).firstMatch
        reveal(article); article.tap()
        // Wait for the expected native element before interacting, so transition timing is not mistaken for
        // readiness.
        XCTAssertTrue(app.navigationBars["Buying new: where your money goes"].waitForExistence(timeout: 5))
        // Look up an element in the accessibility tree; a query alone does not prove that it exists or is
        // tappable.
        let source = app.links["Micro Center bundle deals (External)"].firstMatch
        reveal(source)
        // Require that the native element can actually receive interaction, not merely that its label
        // exists in the tree.
        XCTAssertTrue(source.isHittable)
        capture("AX5 shopping advice and source remain reachable")
        app.navigationBars.buttons.firstMatch.tap()
        app.navigationBars.buttons.firstMatch.tap()
        tap("learnTopic-Peripherals and displays")
        let panel = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Tandem OLED displays")).firstMatch
        reveal(panel); panel.tap()
        XCTAssertTrue(app.navigationBars["Tandem OLED displays"].waitForExistence(timeout: 5))
        capture("AX5 individual panel article")
    }

    // Verify the scenario: largest Text Motherboard Topic Remains Readable And Opens.
    func testLargestTextMotherboardTopicRemainsReadableAndOpens() {
        // Supply arguments for the next app launch; changing this array does not reconfigure an already
        // running process.
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        // Launch the installed app using the arguments and test-workspace configuration prepared for this
        // case.
        app.launch()
        tap("Learn")
        // Look up an element in the accessibility tree; a query alone does not prove that it exists or is
        // tappable.
        let title = app.staticTexts["Motherboards"].firstMatch
        reveal(title)
        XCTAssertTrue(app.windows.firstMatch.frame.contains(title.frame))
        capture("AX5 full motherboard topic label")
        tap("learnTopic-Motherboards")
        // Wait for the expected native element before interacting, so transition timing is not mistaken for
        // readiness.
        XCTAssertTrue(app.navigationBars["Motherboards"].waitForExistence(timeout: 5))
    }

    // Verify the scenario: CPU Ranking Title Scales Through Largest Text Size.
    func testCPURankingTitleScalesThroughLargestTextSize() throws {
        let normalFont = UIFont.preferredFont(forTextStyle: .headline,
            compatibleWith: UITraitCollection(preferredContentSizeCategory: .large))
        let largeFont = UIFont.preferredFont(forTextStyle: .headline,
            compatibleWith: UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge))
        // Compare the same row title at two text sizes using the system headline's own
        // line-height ratio. A generous fixed minimum alone would not prove that text actually scaled.
        var normalHeight: CGFloat?
        for category in ["UICTContentSizeCategoryL", "UICTContentSizeCategoryAccessibilityXXXL"] {
            // Supply arguments for the next app launch; changing this array does not reconfigure an already
            // running process.
            app.launchArguments = ["-UIPreferredContentSizeCategoryName", category]
            // Launch the installed app using the arguments and test-workspace configuration prepared for
            // this case.
            app.launch()
            tap("Compare")
            tap("Component type: GPU")
            app.tapComparisonMenuOption("CPU")
            // Wait for the expected native element before interacting, so transition timing is not mistaken
            // for readiness.
            XCTAssertTrue(app.staticTexts["cpuPlottedCount"].waitForExistence(timeout: 10))
            let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Highlight Ryzen 7 9850X3D,")).firstMatch
            reveal(row)
            let title = row.staticTexts["Ryzen 7 9850X3D"]
            XCTAssertTrue(title.exists)
            if let normalHeight {
                // Allow the same pixel/leading tolerance as the app-heading check.
                XCTAssertGreaterThanOrEqual(title.frame.height,
                    normalHeight * largeFont.lineHeight / normalFont.lineHeight * 0.97)
            } else {
                normalHeight = title.frame.height
            }
            capture("CPU ranking title at " + category)
            // End the process; persisted fixture files remain separate from the process’s in-memory state.
            app.terminate()
        }
    }
    // Verify the scenario: privacy Policy Route Retains Learn Search And Filters.
    func testPrivacyPolicyRouteRetainsLearnSearchAndFilters() {
        // Launch the installed app using the arguments and test-workspace configuration prepared for this
        // case.
        app.launch()
        tap("Learn")
        tap("articleFilters")
        let category = app.switches["filterChoice-article-category-text-BUILD ESSENTIALS"].firstMatch
        reveal(category)
        category.tap()
        tap("filtersDone")
        let search = app.descendants(matching: .any)["articleSearchField"].firstMatch
        reveal(search)
        search.tap()
        search.typeText("no-such-policy-guide")
        tap("articleSearchFieldKeyboardDone")
        // Look up an element in the accessibility tree; a query alone does not prove that it exists or is
        // tappable.
        let results = app.staticTexts["articleSearchCount"].label
        let filters = app.staticTexts["articleFiltersCount"].label
        XCTAssertTrue(results.contains("0 of"))
        XCTAssertTrue(filters.contains("1"))
        tap("privacyPolicyEntry")
        // Wait for the expected native element before interacting, so transition timing is not mistaken for
        // readiness.
        XCTAssertTrue(app.navigationBars["Privacy Policy"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["privacyPolicyTitle"].label, "Red Computing Privacy Policy")
        XCTAssertEqual(app.staticTexts["privacyPolicyEffectiveDate"].label, "Effective date: December 11, 2026")
        reveal(app.links["privacyPolicyContactLink"], scrollViewIdentifier: "privacyPolicyScroll")
        XCTAssertEqual(app.links["privacyPolicyContactLink"].label, "Email privacy contact: daviddelano@outlook.com")
        reveal(app.links["privacyPolicyWebsiteLink"], scrollViewIdentifier: "privacyPolicyScroll")
        XCTAssertTrue(app.links["privacyPolicyWebsiteLink"].label.contains("Open Privacy Policy on Website"))
        capture("Native privacy policy from empty filtered Learn results")
        tap("Compare")
        XCTAssertTrue(app.navigationBars["Compare"].waitForExistence(timeout: 5))
        tap("Learn")
        XCTAssertTrue(app.navigationBars["Privacy Policy"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Learn"].waitForExistence(timeout: 5))
        XCTAssertEqual(search.value as? String, "no-such-policy-guide")
        XCTAssertEqual(app.staticTexts["articleSearchCount"].label, results)
        XCTAssertEqual(app.staticTexts["articleFiltersCount"].label, filters)
        tap("privacyPolicyEntry")
        XCTAssertTrue(app.navigationBars["Privacy Policy"].waitForExistence(timeout: 5))
    }

    // Verify the scenario: privacy Policy Largest Text Has Complete Ordered Sections And Accessible Links.
    func testPrivacyPolicyLargestTextHasCompleteOrderedSectionsAndAccessibleLinks() throws {
        // Supply arguments for the next app launch; changing this array does not reconfigure an already
        // running process.
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
        // Configure the next test launch without editing the app’s normal scheme environment.
        app.launchEnvironment["RED_COMPUTING_TEST_ONBOARDING"] = "enabled"
        app.launchEnvironment["RED_COMPUTING_TEST_REDUCE_MOTION"] = "enabled"
        // Launch the installed app using the arguments and test-workspace configuration prepared for this
        // case.
        app.launch()
        // Look up an element in the accessibility tree; a query alone does not prove that it exists or is
        // tappable.
        let introSkip = app.buttons["Skip Intro"]
        // Wait for the expected native element before interacting, so transition timing is not mistaken for
        // readiness.
        XCTAssertTrue(introSkip.waitForExistence(timeout: 8))
        // Require that the native element can actually receive interaction, not merely that its label
        // exists in the tree.
        XCTAssertTrue(introSkip.isHittable)
        introSkip.tap()
        let tourSkip = app.buttons["onboardingExit"]
        XCTAssertTrue(tourSkip.waitForExistence(timeout: 8))
        XCTAssertTrue(tourSkip.isHittable)
        XCTAssertTrue(app.windows.firstMatch.frame.contains(tourSkip.frame))
        tourSkip.tap()
        XCTAssertTrue(tourSkip.waitForNonExistence(timeout: 5))
        tap("Learn")
        tap("privacyPolicyEntry")
        XCTAssertTrue(app.navigationBars["Privacy Policy"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["privacyPolicyTitle"].waitForExistence(timeout: 5))
        let styles: [(String, UIFont.TextStyle)] = [("privacyPolicyTitle", .title1),
                                                  ("privacyPolicyEffectiveDate", .body),
                                                  ("About this policy", .title2)]
        var standardHeights: [String: CGFloat] = [:]
        for (identifier, _) in styles {
            let text = app.staticTexts[identifier].firstMatch
            XCTAssertTrue(text.waitForExistence(timeout: 5))
            standardHeights[identifier] = text.frame.height
        }
        capture("Policy semantic text at standard size")
        // End the process; persisted fixture files remain separate from the process’s in-memory state.
        app.terminate()
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        XCTAssertFalse(app.buttons["Skip Intro"].waitForExistence(timeout: 2))
        tap("Learn")
        tap("privacyPolicyEntry")
        XCTAssertTrue(app.navigationBars["Privacy Policy"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["privacyPolicyTitle"].waitForExistence(timeout: 5))
        for (identifier, style) in styles {
            let standard = try XCTUnwrap(standardHeights[identifier])
            let normalFont = UIFont.preferredFont(forTextStyle: style,
                compatibleWith: UITraitCollection(preferredContentSizeCategory: .large))
            let largestFont = UIFont.preferredFont(forTextStyle: style,
                compatibleWith: UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge))
            // Match the existing heading-growth convention: allow 3% for bold
            // leading/pixel rounding; additional wrapping may increase height further.
            let minimumGrowth = largestFont.lineHeight / normalFont.lineHeight * 0.97
            XCTAssertGreaterThanOrEqual(app.staticTexts[identifier].firstMatch.frame.height, standard * minimumGrowth)
        }
        reveal(app.staticTexts["privacyPolicyEffectiveDate"], scrollViewIdentifier: "privacyPolicyScroll")
        XCTAssertEqual(app.staticTexts["privacyPolicyEffectiveDate"].label, "Effective date: December 11, 2026")
        reveal(app.links["privacyPolicyContactLink"], scrollViewIdentifier: "privacyPolicyScroll")
        capture("AX5 privacy contact and approved metadata")
        reveal(app.links["privacyPolicyWebsiteLink"], scrollViewIdentifier: "privacyPolicyScroll")
        var auditTypes: XCUIAccessibilityAuditType = .all
        let topTabs = ["My Builds", "Compare", "Learn"].map { app.buttons[$0].firstMatch }
        if topTabs.allSatisfy({ $0.exists && $0.isHittable && $0.frame.maxY < app.windows.firstMatch.frame.midY }) {
            // Reuse the established native iPad top-tab limitation documented in
            // AccessibilityCorrections.txt; owned policy styles are measured above.
            auditTypes.subtract(.dynamicType)
            print("NATIVE TOP-TAB FONT AUDIT LIMITATION: policy title/body/heading growth checked against system metrics; native bar large-content viewing remains a human check.")
        }
        // Run the requested automated audit; any issue handler below remains distinct from human
        // accessibility verification.
        try app.performAccessibilityAudit(for: auditTypes) { issue in
            let viewport = self.app.scrollViews["privacyPolicyScroll"].firstMatch
            let windowFrame = self.app.windows.firstMatch.frame
            let readingFrame = viewport.frame.intersection(windowFrame)
            var context = "Policy viewport: \(readingFrame)\nWindow: \(windowFrame)"
            var isWhollyClippedPolicyContrast = false
            let navigationBar = self.app.navigationBars["Privacy Policy"].firstMatch
            let tabBar = self.app.tabBars.firstMatch
            if navigationBar.exists { context += "\nNavigation: \(navigationBar.frame)" }
            if tabBar.exists { context += "\nTab bar: \(tabBar.frame)" }
            if let element = issue.element {
                let exists = element.exists
                context += "\nIssue element exists: \(exists)"
                if exists {
                    let frame = element.frame
                    let hittable = element.isHittable
                    let label = element.label
                    context += "; label: \(label); frame: \(frame); hittable: \(hittable)"
                    // Audits target onscreen content. The SDK also reported a paragraph
                    // 63 points below this clipped reader; preserve failures for any
                    // intersecting text, controls, chrome, or other audit category.
                    isWhollyClippedPolicyContrast = issue.auditType == .contrast
                        && element.elementType == .staticText && !hittable
                        && !readingFrame.isEmpty && !frame.isEmpty && !frame.intersects(readingFrame)
                        && viewport.staticTexts.matching(NSPredicate(format: "label == %@", label)).firstMatch.exists
                }
                context += "\nWholly clipped policy contrast: \(isWhollyClippedPolicyContrast)"
            }
            let evidence = XCTAttachment(string: context + "\n" + self.app.debugDescription)
            evidence.name = "Privacy audit geometry and hierarchy"
            evidence.lifetime = .keepAlways
            self.add(evidence)
            print(context)
            // No wording/identifier-specific exceptions or visible-content contrast waivers.
            return isWhollyClippedPolicyContrast
        }
        capture("AX5 privacy website action")
        // Headings are short enough to expose fully even when paragraphs exceed a viewport.
        // This follows the actual native reading route to its last section at the largest size.
        // A seven-paragraph section spans many screens, so use a larger finite scroll budget.
        for heading in ["About this policy", "Information stored on your device",
                        "App data collection, advertising, and tracking", "Sharing, copying, and importing builds",
                        "Local storage, retention, and deletion", "External websites", "Apple services and beta feedback",
                        "Support communications", "Privacy and support website", "Service providers and data protection",
                        "Your choices and privacy requests", "Changes and contact"] {
            reveal(app.staticTexts[heading].firstMatch, maximumGestures: 100, scrollViewIdentifier: "privacyPolicyScroll")
            XCTAssertTrue(app.staticTexts[heading].firstMatch.isHittable)
        }
        capture("AX5 privacy reader reaches final approved section")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Learn"].waitForExistence(timeout: 5))
    }
}
