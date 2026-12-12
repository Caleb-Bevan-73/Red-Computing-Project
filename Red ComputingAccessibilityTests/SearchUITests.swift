// Exercises search and filter flows, including keyboard entry and accessible result feedback.
// Reading these checks: SearchUITests keeps its fixtures and expected outcomes together.
// Each case sets up its own scenario, performs the operation, then asserts the promised behavior.

import XCTest
import XCUIAutomation

@MainActor
final class SearchUITests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "com.red-apps.red-computing")
    private var usesDisposableDevice = false
    private var minimumKeypadDismissPoint: CGPoint?

    // Require the disposable-device test environment and prepare this case’s isolated launch configuration.
    override func setUpWithError() throws {
        continueAfterFailure = false
        let device = ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] ?? ""
        try XCTSkipUnless(device.contains("Red Computing Accessibility "), "Disposable simulators only.")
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
        guard usesDisposableDevice else { return }
        // End the process; persisted fixture files remain separate from the process’s in-memory state.
        app.terminate()
    }

    // Dismiss an actually present numeric keypad rather than assuming every environment shows the same
    // keyboard state.
    @discardableResult
    private func dismissMinimumKeypadIfPresent() -> Bool {
        let keypad = app.popovers.containing(.key, identifier: "1").firstMatch
        guard keypad.exists else { return false }
        // A modal numeric keypad hides the sheet's accessibility subtree.
        // Reuse a point measured in its native navigation bar before focusing;
        // never drag through keypad keys or infer a hidden control's position.
        guard let point = minimumKeypadDismissPoint, !keypad.frame.contains(point) else {
            XCTFail("No measured navigation-bar point outside the numeric keypad")
            return false
        }
        let screen = app.frame
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: point.x - screen.minX, dy: point.y - screen.minY)).tap()
        XCTAssertTrue(keypad.waitForNonExistence(timeout: 5))
        // Wait for the expected native element before interacting, so transition timing is not mistaken for
        // readiness.
        XCTAssertTrue(app.buttons["filtersDone"].waitForExistence(timeout: 5),
                      "Dismiss only the native keypad, preserving the Filters task")
        return true
    }

    // Use the helper’s bounded native scrolling and exposure checks before the caller interacts with this
    // target.
    private func reveal(_ element: XCUIElement) {
        dismissMinimumKeypadIfPresent()
        // Wait for the expected native element before interacting, so transition timing is not mistaken for
        // readiness.
        XCTAssertTrue(element.waitForExistence(timeout: 8))
        for _ in 0..<40 {
            // The native popover can appear after input or a presentation
            // transition. Recheck before every gesture, not just after typing.
            if dismissMinimumKeypadIfPresent() { continue }
            // Native vertical text inputs can expose an inner scroll view.
            // Use the largest clipped viewport and exclude the software keyboard.
            let screen = app.frame
            var visibleArea = screen
            var viewport = CGRect.null
            for scroll in app.scrollViews.allElementsBoundByIndex {
                let candidate = scroll.frame.intersection(screen)
                if !candidate.isNull && (viewport.isNull || candidate.width * candidate.height > viewport.width * viewport.height) {
                    viewport = candidate
                }
            }
            if viewport.isNull { viewport = screen }
            let keyboard = app.keyboards.firstMatch
            if keyboard.exists {
                let keyboardFrame = keyboard.frame.intersection(screen)
                // Only a docked keyboard occludes the full width below its
                // top edge; a floating keypad must not erase that viewport.
                if !keyboardFrame.isNull, keyboardFrame.width >= screen.width * 0.9 {
                    visibleArea = CGRect(x: screen.minX, y: screen.minY,
                                         width: screen.width, height: keyboardFrame.minY - screen.minY)
                    viewport = viewport.intersection(visibleArea)
                }
            }
            // Look up an element in the accessibility tree; a query alone does not prove that it exists or
            // is tappable.
            let filterDone = app.buttons["filtersDone"]
            if filterDone.exists {
                // SwiftUI exposes the sheet scroll frame behind safe-area
                // chrome. Keep targets above the adaptive footer; native
                // isHittable alone can accept a field under its background.
                let navigationFrame = app.navigationBars["Filters"].frame
                let top = navigationFrame.maxY
                let bottom = min(visibleArea.maxY, filterDone.frame.minY - 16)
                viewport = viewport.intersection(CGRect(x: navigationFrame.minX, y: top,
                    width: navigationFrame.width, height: max(0, bottom - top)))
            }
            let frame = element.frame
            if viewport.contains(frame) && (element.isHittable || !element.isEnabled) { return }
            // Pinned native headers/footers sit outside the scrolling viewport.
            // Require the full control to be visible above the keyboard.
            if element.isHittable && visibleArea.contains(frame)
                && (!filterDone.exists || element.identifier == "filtersDone")
                && (frame.maxY <= viewport.minY || frame.minY >= viewport.maxY) { return }
            // Move toward the target's center but clamp each gesture to the current
            // viewport. Reacquire geometry on the next iteration instead of trusting an old frame.
            let distance = min(max(frame.midY - viewport.midY, -viewport.height * 0.45), viewport.height * 0.45)
            let origin = app.coordinate(withNormalizedOffset: .zero)
            // Pan in the outer gutter rather than dragging a focused native
            // text editor, which consumes the gesture for editing/selection.
            let gutter = min(12, viewport.width * 0.05)
            let panX = filterDone.exists ? viewport.maxX - gutter : viewport.minX + gutter
            origin.withOffset(CGVector(dx: panX, dy: viewport.midY + distance / 2))
                // Narrow keyboard viewports need the same controlled pace as
                // modal sheets to avoid oscillating past large text controls.
                .press(forDuration: 0.05,
                       thenDragTo: origin.withOffset(CGVector(dx: panX, dy: viewport.midY - distance / 2)),
                       withVelocity: .slow,
                       thenHoldForDuration: 0.2)
        }
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = "Unexposed control hierarchy"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
        capture("Unexposed control: \(element.label)")
        XCTFail("Could not expose \(element.label)")
    }

    // Vertical SwiftUI inputs can expose different native text-control types.
    // Find the stable app identifier across element types instead of assuming UITextField.
    private func field(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    private func enter(_ query: String, in id: String) {
        let input = field(id)
        reveal(input)
        if id == "filterMinimum-minimum-benchmark" {
            let navigation = app.navigationBars["Filters"]
            XCTAssertTrue(navigation.exists)
            let frame = navigation.frame
            minimumKeypadDismissPoint = CGPoint(x: frame.maxX - frame.width * 0.1, y: frame.midY)
        }
        input.tap()
        let keyboard = app.keyboards.firstMatch
        var keyboardReady = keyboard.waitForExistence(timeout: 5)
        let device = ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] ?? ""
        if !keyboardReady, device.contains("iPad"), id == "filterMinimum-minimum-benchmark" {
            // iPad can retain focus with only its native input assistant after
            // reopening/clearing this field. Explicitly request onscreen input;
            // a focused field alone must not satisfy this keyboard test.
            let keyboardButton = app.buttons["Keyboard"]
            if keyboardButton.exists {
                capture("Native iPad input assistant before showing keyboard")
                keyboardButton.tap()
                // Look up an element in the accessibility tree; a query alone does not prove that it exists
                // or is tappable.
                let showKeyboard = app.buttons["Show Keyboard"]
                if showKeyboard.waitForExistence(timeout: 2) {
                    showKeyboard.tap()
                }
                keyboardReady = keyboard.waitForExistence(timeout: 5)
            }
        }
        if !keyboardReady {
            let hierarchy = XCTAttachment(string: app.debugDescription)
            hierarchy.name = "Input presentation failure: " + id
            hierarchy.lifetime = .keepAlways
            add(hierarchy)
            capture("Missing onscreen keyboard: " + id)
        }
        XCTAssertTrue(keyboardReady, "Expected onscreen keyboard for " + id)
        input.typeText(query)
        if id == "filterMinimum-minimum-benchmark" {
            XCTAssertEqual(input.value as? String, query,
                           "Numeric entry must match the requested value before dismissal")
        }
    }

    // Dismiss search editing through the native keyboard action before continuing with content
    // interactions.
    private func finishSearchEditing(_ id: String) {
        // Look up an element in the accessibility tree; a query alone does not prove that it exists or is
        // tappable.
        let done = app.buttons[id + "KeyboardDone"]
        reveal(done)
        done.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
    }

    // Finish numeric-field editing through the available native keyboard controls.
    private func finishMinimumEditing() {
        let input = field("filterMinimum-minimum-benchmark")
        let originalValue = input.value as? String
        dismissMinimumKeypadIfPresent()
        // Look up an element in the accessibility tree; a query alone does not prove that it exists or is
        // tappable.
        let done = app.buttons["Done Editing Minimum"]
        clear("Done Editing Minimum")
        // Native iPad input can consume the first tap to dismiss/reposition
        // input while retaining focus. Reacquire the still-visible action at
        // its new position once; both editing and keyboard must then end.
        let device = ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] ?? ""
        if device.contains("iPad"), !done.waitForNonExistence(timeout: 2) {
            capture("Native iPad input dismissed before ending editing")
            clear("Done Editing Minimum")
        }
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertEqual(input.value as? String, originalValue)
    }

    private func toggle(_ id: String) {
        let control = app.switches[id]
        reveal(control)
        control.tap()
    }

    // This helper taps a named button; the button determines reset, dismissal,
    // or editing completion. The helper does not erase text by itself.
    private func clear(_ id: String) {
        // Look up an element in the accessibility tree; a query alone does not prove that it exists or is
        // tappable.
        let button = app.buttons[id]
        reveal(button)
        button.tap()
    }

    // Keep actual native screenshot evidence with the test result so a later failure can be inspected.
    private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func chooseCPU(_ prefix: String = "Ryzen 5 7600") {
        let choose = app.buttons.matching(NSPredicate(format: "label == %@ OR label == %@ OR label == %@",
            "Choose Processor", "Ryzen 5 7600", "Core i5-14600K")).firstMatch
        reveal(choose)
        choose.tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch.tap()
    }

    private func browse(_ rawCategory: String) {
        // Look up an element in the accessibility tree; a query alone does not prove that it exists or is
        // tappable.
        let button = app.buttons["Browse \(rawCategory) options and compatibility"]
        reveal(button)
        button.tap()
        // Wait for the expected native element before interacting, so transition timing is not mistaken for
        // readiness.
        XCTAssertTrue(field("componentSearchField").waitForExistence(timeout: 5))
    }

    // Verify the scenario: component Scope Filtering Validation And Hidden Selection.
    func testComponentScopeFilteringValidationAndHiddenSelection() {
        // Launch the installed app using the arguments and test-workspace configuration prepared for this
        // case.
        app.launch()
        chooseCPU()
        browse("Motherboard")
        enter("Z790", in: "componentSearchField")
        // Look up an element in the accessibility tree; a query alone does not prove that it exists or is
        // tappable.
        let blocked = app.buttons["Select ASUS TUF GAMING Z790-PLUS WIFI"]
        reveal(blocked)
        XCTAssertFalse(blocked.isEnabled)
        clear("componentFilters")
        let filter = app.switches["hideKnownIncompatible"]
        reveal(filter)
        filter.tap()
        app.buttons["filtersDone"].tap()
        // Wait for the expected native element before interacting, so transition timing is not mistaken for
        // readiness.
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Text matches are excluded")).firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["componentSearchCount"].label.contains("0 of 7"))
        clear("Reset Filters")
        XCTAssertTrue(blocked.waitForExistence(timeout: 5))
        XCTAssertFalse(blocked.isEnabled)
        XCTAssertTrue((field("componentSearchField").value as? String)?.contains("Z790") == true)
        app.navigationBars.buttons.firstMatch.tap()
        chooseCPU("Core i5-14600K")
        browse("Motherboard")
        XCTAssertTrue((field("componentSearchField").value as? String)?.contains("Z790") == true)
        reveal(blocked)
        XCTAssertTrue(blocked.isEnabled)
        app.navigationBars.buttons.firstMatch.tap()
        chooseCPU()
        browse("CPU")
        enter("Core", in: "componentSearchField")
        XCTAssertTrue(app.staticTexts["hiddenComponentSelection"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["hiddenComponentSelection"].label.contains("Ryzen 5 7600"))
        let guide = app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "Core i5-14600K", "Understand")).firstMatch
        // Resource links remain independent from selection.
        reveal(guide)
        guide.tap()
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue((field("componentSearchField").value as? String)?.contains("Core") == true)
        clear("componentSearchFieldClear")
        XCTAssertTrue(app.staticTexts["componentSearchCount"].label.contains("886 of 886"))
        capture("Component search clear preserves selection")
    }

    // Verify the scenario: expanded Desktop Build Selection Save And Relaunch.
    func testExpandedDesktopBuildSelectionSaveAndRelaunch() {
        // Launch the installed app using the arguments and test-workspace configuration prepared for this
        // case.
        app.launch()
        browse("CPU")
        enter("9800X3D", in: "componentSearchField")
        XCTAssertTrue(app.staticTexts["componentSearchCount"].label.contains("1 of 886"))
        // Look up an element in the accessibility tree; a query alone does not prove that it exists or is
        // tappable.
        let cpu = app.buttons["Select Ryzen 7 9800X3D"]
        reveal(cpu)
        cpu.tap()
        // Wait for the expected native element before interacting, so transition timing is not mistaken for
        // readiness.
        XCTAssertTrue(app.buttons["Remove Processor"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        browse("GPU")
        enter("5070", in: "componentSearchField")
        let gpu = app.buttons["Select GeForce RTX 5070"]
        reveal(gpu)
        gpu.tap()
        XCTAssertTrue(app.buttons["Remove Graphics card"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        clear("Save as New")
        let name = field("buildNameField")
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Desktop Catalog Roundtrip")
        clear("submitBuildName")
        XCTAssertTrue(name.waitForNonExistence(timeout: 5))
        let saved = app.buttons["Open saved build Desktop Catalog Roundtrip"]
        reveal(saved)
        XCTAssertTrue(saved.exists)
        capture("Expanded desktop build saved")
        // End the process; persisted fixture files remain separate from the process’s in-memory state.
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["Ryzen 7 9800X3D"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["GeForce RTX 5070"].exists)
        XCTAssertTrue(app.buttons["Open saved build Desktop Catalog Roundtrip"].exists)
        capture("Expanded desktop build survives relaunch")
    }

    // Verify the scenario: pigtail PSU Connector Count Remains Selectable.
    func testPigtailPSUConnectorCountRemainsSelectable() {
        // Launch the installed app using the arguments and test-workspace configuration prepared for this
        // case.
        app.launch()
        chooseCPU()
        clear("Choose Graphics card")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "GeForce RTX 4070 SUPER")).firstMatch.tap()
        clear("Choose Motherboard")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "ASUS TUF GAMING B650-PLUS WIFI")).firstMatch.tap()
        clear("Choose Power supply")
        let supply = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Corsair RM650e (2025)")).firstMatch
        // Wait for the expected native element before interacting, so transition timing is not mistaken for
        // readiness.
        XCTAssertTrue(supply.waitForExistence(timeout: 5))
        XCTAssertTrue(supply.isEnabled, "Two EPS ends must not be mistaken for one connector")
        supply.tap()
        XCTAssertTrue(app.buttons["Corsair RM650e (2025)"].exists)
        capture("Pigtail PSU with two EPS connectors selected")
    }

    // Verify the scenario: memory Generation Filters And Pre CPU Conflict.
    func testMemoryGenerationFiltersAndPreCPUConflict() {
        // Launch the installed app using the arguments and test-workspace configuration prepared for this
        // case.
        app.launch()
        clear("Choose Motherboard")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "ASUS TUF GAMING B650-PLUS WIFI")).firstMatch.tap()
        XCTAssertTrue(app.buttons["Choose Processor"].exists)
        browse("RAM")
        enter("DDR4", in: "componentSearchField")
        finishSearchEditing("componentSearchField")
        XCTAssertTrue(app.staticTexts["componentSearchCount"].label.contains("2 of 9"))
        // Look up an element in the accessibility tree; a query alone does not prove that it exists or is
        // tappable.
        let blocked = app.buttons["Select Kingston FURY Beast 32 GB DDR4-3200 kit"]
        reveal(blocked)
        XCTAssertFalse(blocked.isEnabled, "The known DDR5 motherboard conflict is independent of CPU selection")
        capture("DDR4 kit blocked on DDR5 board before CPU selection")
        app.navigationBars.buttons.firstMatch.tap()
        browse("CPU")
        enter("14600K", in: "componentSearchField")
        finishSearchEditing("componentSearchField")
        clear("componentFilters")
        toggle("filterChoice-memory-generation-text-DDR5")
        clear("filtersDone")
        // The substring also matches 14600KF; verify the exact K model as well as the total.
        XCTAssertTrue(app.staticTexts["componentSearchCount"].label.contains("2 of 886"))
        XCTAssertTrue(app.buttons["Select Core i5-14600K"].exists)
        clear("componentFiltersReset")
        clear("componentFilters")
        toggle("filterChoice-memory-generation-text-DDR4")
        clear("filtersDone")
        XCTAssertTrue(app.staticTexts["componentSearchCount"].label.contains("2 of 886"))
        XCTAssertTrue(app.buttons["Select Core i5-14600K"].exists)
        capture("Dual-generation CPU remains in each supported memory filter")
    }

    // Select the intended measured raster context through the app’s controls before checking study-specific
    // results.
    private func chooseMeasuredRasterStudy() {
        let suite = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Test suite")).firstMatch
        reveal(suite)
        suite.tap()
        app.tapComparisonMenuOption("2026 published raster table")
        // Look up an element in the accessibility tree; a query alone does not prove that it exists or is
        // tappable.
        let scope = app.buttons["Chart scope"].firstMatch
        reveal(scope)
        scope.tap()
        let estimates = app.switches["Include estimated results (2014 onward)"].firstMatch
        reveal(estimates)
        if estimates.value as? String == "1" { estimates.tap() }
        reveal(scope)
        scope.tap()
    }

    // Verify the scenario: GPU Rankings Keep Chart Highlight And Query Across Resolution.
    func testGPURankingsKeepChartHighlightAndQueryAcrossResolution() {
        // Launch the installed app using the arguments and test-workspace configuration prepared for this
        // case.
        app.launch()
        app.buttons["Compare"].firstMatch.tap()
        chooseMeasuredRasterStudy()
        enter("5090", in: "gpuSearchField")
        XCTAssertTrue(app.staticTexts["gpuSearchCount"].label.contains("1 of 48"))
        XCTAssertTrue(app.staticTexts["hiddenGPUHighlight"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["completeGPUChart"].firstMatch.exists)
        let resolution = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Resolution:")).firstMatch
        reveal(resolution)
        resolution.tap()
        app.buttons["4K"].firstMatch.tap()
        XCTAssertTrue((field("gpuSearchField").value as? String)?.contains("5090") == true)
        XCTAssertTrue(app.staticTexts["gpuSearchCount"].label.contains("1 of 48"))
        XCTAssertTrue(app.staticTexts["hiddenGPUHighlight"].label.contains("RTX 4070 SUPER"))
        clear("gpuSearchFieldClear")
        XCTAssertTrue(app.staticTexts["gpuSearchCount"].label.contains("48 of 48"))
        XCTAssertFalse(app.staticTexts["hiddenGPUHighlight"].exists)
        capture("GPU cleared rankings full chart preserved")
    }

    // Verify the scenario: saved Search Uses Snapshot And Cancel Protects Dirty Editor.
    func testSavedSearchUsesSnapshotAndCancelProtectsDirtyEditor() {
        // Launch the installed app using the arguments and test-workspace configuration prepared for this
        // case.
        app.launch()
        chooseCPU()
        // Look up an element in the accessibility tree; a query alone does not prove that it exists or is
        // tappable.
        let save = app.buttons["Save as New"]
        reveal(save)
        save.tap()
        let name = field("buildNameField")
        // Wait for the expected native element before interacting, so transition timing is not mistaken for
        // readiness.
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Search Snapshot")
        app.buttons["submitBuildName"].tap()
        XCTAssertTrue(name.waitForNonExistence(timeout: 5))
        chooseCPU("Core i5-14600K")
        enter("Core", in: "savedBuildSearchField")
        XCTAssertTrue(app.staticTexts["savedBuildSearchCount"].label.contains("0 of 1"))
        XCTAssertTrue(app.buttons["Save as New"].exists)
        clear("savedBuildSearchFieldClear")
        enter("Ryzen", in: "savedBuildSearchField")
        XCTAssertTrue(app.staticTexts["savedBuildSearchCount"].label.contains("1 of 1"))
        let result = app.buttons["Open saved build Search Snapshot"]
        reveal(result)
        result.tap()
        XCTAssertTrue(app.buttons["Save and Continue"].waitForExistence(timeout: 5))
        if app.buttons["Cancel"].exists { app.buttons["Cancel"].tap() }
        else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.15)).tap() }
        XCTAssertTrue(app.buttons["Save and Continue"].waitForNonExistence(timeout: 5))
        XCTAssertTrue((field("savedBuildSearchField").value as? String)?.contains("Ryzen") == true)
        app.buttons["Learn"].firstMatch.tap()
        app.buttons["My Builds"].firstMatch.tap()
        XCTAssertTrue((field("savedBuildSearchField").value as? String)?.contains("Ryzen") == true)
        let current = app.buttons["Core i5-14600K"].firstMatch
        reveal(current)
        XCTAssertTrue(current.exists)
        capture("Snapshot search retains dirty current CPU after cancellation")
    }

    // Verify the scenario: learn Category Multiword Navigation And Clear.
    func testLearnCategoryMultiwordNavigationAndClear() {
        // Launch the installed app using the arguments and test-workspace configuration prepared for this
        // case.
        app.launch()
        app.buttons["Learn"].firstMatch.tap()
        enter("DDR5 essentials", in: "articleSearchField")
        XCTAssertTrue(app.staticTexts["articleSearchCount"].label.contains("1 of 73"))
        let match = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Start with the platform")).firstMatch
        reveal(match)
        match.tap()
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue((field("articleSearchField").value as? String)?.contains("DDR5 essentials") == true)
        clear("articleSearchClear")
        enter("no-such-guide", in: "articleSearchField")
        XCTAssertTrue(app.staticTexts["articleSearchCount"].label.contains("0 of 73"))
        clear("articleSearchClear")
        XCTAssertTrue(app.staticTexts["articleSearchCount"].label.contains("73 of 73"))
        capture("Learn search clear restores library")
    }

    // Verify the scenario: largest Text Inputs Clear And Keyboard Across Scopes.
    func testLargestTextInputsClearAndKeyboardAcrossScopes() {
        // Supply arguments for the next app launch; changing this array does not reconfigure an already
        // running process.
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        // Launch the installed app using the arguments and test-workspace configuration prepared for this
        // case.
        app.launch()
        enter("Long cafe build 7600", in: "savedBuildSearchField")
        XCTAssertGreaterThanOrEqual(field("savedBuildSearchField").frame.height, 44)
        capture("AX5 saved search keyboard")
        clear("savedBuildSearchFieldClear")
        // Finish parent editing before navigation; otherwise Back restores its
        // keyboard and covers the native tab bar on the following transition.
        finishSearchEditing("savedBuildSearchField")
        browse("CPU")
        enter("Ryzen long model name", in: "componentSearchField")
        XCTAssertLessThanOrEqual(field("componentSearchField").frame.maxX, app.frame.maxX)
        capture("AX5 component search keyboard")
        clear("componentSearchFieldClear")
        finishSearchEditing("componentSearchField")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Compare"].firstMatch.tap()
        chooseMeasuredRasterStudy()
        enter("5090", in: "gpuSearchField")
        capture("AX5 GPU search keyboard")
        clear("gpuSearchFieldClear")
        XCTAssertTrue(app.staticTexts["gpuSearchCount"].label.contains("48 of 48"))
        finishSearchEditing("gpuSearchField")
        app.buttons["Learn"].firstMatch.tap()
        enter("essentials DDR5", in: "articleSearchField")
        capture("AX5 Learn search keyboard")
        clear("articleSearchClear")
        XCTAssertTrue(app.staticTexts["articleSearchCount"].label.contains("73 of 73"))
    }

    // Verify the scenario: RAM Filters Live ORAND Dismissal And Reset.
    func testRAMFiltersLiveORANDDismissalAndReset() {
        // Launch the installed app using the arguments and test-workspace configuration prepared for this
        // case.
        app.launch()
        browse("RAM")
        clear("componentFilters")
        toggle("filterChoice-capacity-integer-64")
        XCTAssertTrue(app.staticTexts["filterSheetResults"].label.contains("3 of 9"))
        toggle("filterChoice-capacity-integer-32")
        XCTAssertTrue(app.staticTexts["filterSheetResults"].label.contains("8 of 9"))
        toggle("filterChoice-memory-generation-text-DDR5")
        clear("filtersDone")
        XCTAssertTrue(app.staticTexts["componentFiltersCount"].label.contains("2"))
        enter("64", in: "componentSearchField")
        XCTAssertTrue(app.staticTexts["componentSearchCount"].label.contains("3 of 9"))
        clear("componentSearchFieldClear")
        XCTAssertTrue(app.staticTexts["componentFiltersCount"].label.contains("2"))
        app.navigationBars.buttons.firstMatch.tap()
        browse("Motherboard")
        XCTAssertFalse(app.staticTexts["componentFiltersCount"].exists)
        app.navigationBars.buttons.firstMatch.tap()
        browse("RAM")
        XCTAssertTrue(app.staticTexts["componentFiltersCount"].label.contains("2"))
        clear("removeFilter-capacity")
        XCTAssertTrue(app.staticTexts["componentFiltersCount"].label.contains("1"))
        enter("64", in: "componentSearchField")
        clear("componentFiltersReset")
        XCTAssertTrue((field("componentSearchField").value as? String)?.contains("64") == true)
        XCTAssertTrue(app.staticTexts["componentSearchCount"].label.contains("3 of 9"))
        capture("RAM filters reset preserves search")
    }

    // Verify the scenario: benchmark Minimum Keyboard Resolution And Hidden Highlight.
    func testBenchmarkMinimumKeyboardResolutionAndHiddenHighlight() {
        // Launch the installed app using the arguments and test-workspace configuration prepared for this
        // case.
        app.launch()
        app.buttons["Compare"].firstMatch.tap()
        chooseMeasuredRasterStudy()
        clear("gpuFilters")
        enter("150", in: "filterMinimum-minimum-benchmark")
        finishMinimumEditing()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        capture("Benchmark minimum live results")
        clear("filtersDone")
        XCTAssertTrue(app.staticTexts["hiddenGPUHighlight"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["completeGPUChart"].firstMatch.exists)
        // Look up an element in the accessibility tree; a query alone does not prove that it exists or is
        // tappable.
        let countBefore = app.staticTexts["gpuSearchCount"].label
        let resolution = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Resolution:")).firstMatch
        reveal(resolution)
        resolution.tap()
        app.buttons["4K"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["gpuSearchCount"].label.contains("0 of 48"))
        XCTAssertNotEqual(app.staticTexts["gpuSearchCount"].label, countBefore)
        XCTAssertTrue(app.staticTexts["hiddenGPUHighlight"].label.contains("RTX 4070 SUPER"))
        clear("gpuFilters")
        XCTAssertTrue((field("filterMinimum-minimum-benchmark").value as? String)?.contains("150") == true)
        clear("clearFilter-minimum-benchmark")
        enter("-1", in: "filterMinimum-minimum-benchmark")
        finishMinimumEditing()
        XCTAssertTrue(app.staticTexts["filterValidation-minimum-benchmark"].exists)
        clear("filtersDone")
        clear("gpuFiltersReset")
        XCTAssertTrue(app.staticTexts["gpuSearchCount"].label.contains("48 of 48"))
        XCTAssertFalse(app.staticTexts["hiddenGPUHighlight"].exists)
        capture("Benchmark filter reset restores rankings and highlight")
    }

    // Verify the scenario: learn Filters Search Navigation And Interactive Dismissal.
    func testLearnFiltersSearchNavigationAndInteractiveDismissal() {
        // Launch the installed app using the arguments and test-workspace configuration prepared for this
        // case.
        app.launch()
        app.buttons["Learn"].firstMatch.tap()
        clear("articleFilters")
        toggle("filterChoice-article-category-text-BUILD ESSENTIALS")
        XCTAssertTrue(app.staticTexts["filterSheetResults"].label.contains("2 of 73"))
        // Dismissing the live sheet must preserve criteria.
        let sheetBar = app.navigationBars["Filters"]
        sheetBar.swipeDown()
        XCTAssertTrue(app.buttons["filtersDone"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["articleFiltersCount"].label.contains("1"))
        enter("DDR5", in: "articleSearchField")
        XCTAssertTrue(app.staticTexts["articleSearchCount"].label.contains("1 of 73"))
        let match = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Start with the platform")).firstMatch
        reveal(match)
        match.tap()
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["articleFiltersCount"].label.contains("1"))
        clear("articleSearchClear")
        XCTAssertTrue(app.staticTexts["articleSearchCount"].label.contains("2 of 73"))
        enter("raster", in: "articleSearchField")
        XCTAssertTrue(app.staticTexts["articleSearchCount"].label.contains("0 of 73"))
        finishSearchEditing("articleSearchField")
        clear("articleFiltersReset")
        XCTAssertTrue((field("articleSearchField").value as? String)?.contains("raster") == true)
        XCTAssertTrue(app.staticTexts["articleSearchCount"].label.contains("of 73"))
        XCTAssertFalse(app.staticTexts["articleSearchCount"].label.contains("0 of 73"))
        capture("Learn reset preserves search")
    }

    // Verify the scenario: largest Text Filter Sheet Wraps And Keyboard Works.
    func testLargestTextFilterSheetWrapsAndKeyboardWorks() throws {
        // Supply arguments for the next app launch; changing this array does not reconfigure an already
        // running process.
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        // Launch the installed app using the arguments and test-workspace configuration prepared for this
        // case.
        app.launch()
        app.buttons["Compare"].firstMatch.tap()
        chooseMeasuredRasterStudy()
        clear("gpuFilters")
        let input = field("filterMinimum-minimum-benchmark")
        enter("999", in: "filterMinimum-minimum-benchmark")
        XCTAssertGreaterThanOrEqual(input.frame.height, 44)
        XCTAssertLessThanOrEqual(input.frame.maxX, app.frame.maxX)
        finishMinimumEditing()
        // Look up an element in the accessibility tree; a query alone does not prove that it exists or is
        // tappable.
        let notice = app.staticTexts["filterValidation-minimum-benchmark"]
        reveal(notice)
        XCTAssertLessThanOrEqual(notice.frame.maxX, app.frame.maxX)
        capture("AX5 minimum field and wrapping validation")
        clear("filtersDone")
        XCTAssertTrue(app.staticTexts["gpuFiltersCount"].label.contains("1"))
        clear("gpuFiltersReset")
        app.buttons["Learn"].firstMatch.tap()
        clear("articleFilters")
        let category = app.switches["filterChoice-article-category-text-BUILD ESSENTIALS"]
        reveal(category)
        XCTAssertLessThanOrEqual(category.frame.maxX, app.frame.maxX)
        category.tap()
        capture("AX5 article choices")
        clear("filtersDone")
        XCTAssertTrue(app.staticTexts["articleSearchCount"].label.contains("2 of 73"))
    }
}
