// Exercises build sharing and import flows through the app's visible controls.
// Reading these checks: BuildSharingUITests keeps its fixtures and expected outcomes together.
// Each case sets up its own scenario, performs the operation, then asserts the promised behavior.

import XCTest
import XCUIAutomation

@MainActor
final class BuildSharingUITests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "com.red-apps.red-computing")
    private var usesDisposableDevice = false
    private var files: [URL] = []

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
        for url in files { try? FileManager.default.removeItem(at: url) }
    }

    // Use the helper’s bounded native scrolling and exposure checks before the caller interacts with this
    // target.
    private func reveal(_ element: XCUIElement) {
        // Wait for the expected native element before interacting, so transition timing is not mistaken for
        // readiness.
        XCTAssertTrue(element.waitForExistence(timeout: 8))
        for _ in 0..<14 {
            let viewport = app.scrollViews.firstMatch.frame
            let frame = element.frame
            if element.isHittable && (viewport.contains(frame) || frame.maxY <= viewport.minY) { return }
            // Move a measured distance instead of alternating full-screen swipes
            // past a control clipped at the tab bar.
            let distance = min(max(frame.midY - viewport.midY, -viewport.height * 0.45), viewport.height * 0.45)
            let origin = app.coordinate(withNormalizedOffset: .zero)
            let start = origin.withOffset(CGVector(dx: viewport.midX, dy: viewport.midY + distance / 2))
            let end = origin.withOffset(CGVector(dx: viewport.midX, dy: viewport.midY - distance / 2))
            // End the drag at rest. Native release momentum can otherwise
            // overshoot a large control in alternating directions at AX5.
            start.press(forDuration: 0.05, thenDragTo: end,
                        withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        let hierarchy = XCTAttachment(string: "Viewport: \(app.scrollViews.firstMatch.frame)\nTarget: \(element.frame)\n\(app.debugDescription)")
        hierarchy.name = "Unexposed sharing control hierarchy"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
        capture("Unexposed sharing control: \(element.label)")
        XCTFail("The control could not be fully exposed: \(element.label)")
    }

    // Keep actual native screenshot evidence with the test result so a later failure can be inspected.
    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    // Choose an editor section through the real jump menu instead of directly setting a hidden scroll
    // offset.
    private func jump(to section: String) {
        // Look up an element in the accessibility tree; a query alone does not prove that it exists or is
        // tappable.
        let menu = app.buttons["buildSectionJump"]
        // Require that the native element can actually receive interaction, not merely that its label
        // exists in the tree.
        XCTAssertTrue(menu.wait(for: \.isHittable, toEqual: true, timeout: 5))
        menu.tap()
        let destination = app.buttons[section].firstMatch
        // Wait for the expected native element before interacting, so transition timing is not mistaken for
        // readiness.
        XCTAssertTrue(destination.waitForExistence(timeout: 5))
        destination.tap()
    }

    // Dismiss the system-owned share surface through the suite’s native dismissal workflow.
    private func dismissNativeShareSheet(_ name: String) {
        let activity = app.otherElements["ActivityListView"].firstMatch
        // A cold iPad system share service took about 12 seconds to expose
        // this native view in captured runs; await presentation, not a delay.
        XCTAssertTrue(activity.waitForExistence(timeout: 15))
        capture(name)
        // iPad exposes covered parent dismissal regions with the same ID.
        // Resolve the actionable region instead of choosing a background one.
        let dismissRegions = app.otherElements.matching(identifier: "PopoverDismissRegion")
        let popover = app.popovers.containing(.other, identifier: "ActivityListView").firstMatch
        if app.frame.width < 600, popover.exists {
            // Outside taps did not reliably dismiss the captured compact card.
            // Keep the entire drag on its native header/card so the containing
            // Share Build task cannot receive an app-wide dismissal gesture.
            let header = popover.navigationBars.firstMatch
            // Wait for the expected native element before interacting, so transition timing is not mistaken
            // for readiness.
            XCTAssertTrue(header.waitForExistence(timeout: 5))
            let start = header.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
            let end = popover.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95))
            start.press(forDuration: 0.05, thenDragTo: end,
                        withVelocity: .slow, thenHoldForDuration: 0.2)
        } else if let dismissRegion = dismissRegions.allElementsBoundByIndex.first(where: { $0.isHittable }) {
            dismissActivityPopover(using: dismissRegion)
        } else {
            // Look up an element in the accessibility tree; a query alone does not prove that it exists or
            // is tappable.
            let close = app.buttons["Close"].firstMatch
            // Require that the native element can actually receive interaction, not merely that its label
            // exists in the tree.
            XCTAssertTrue(close.wait(for: \.isHittable, toEqual: true, timeout: 5))
            close.tap()
        }
        let dismissed = activity.waitForNonExistence(timeout: 5)
        if !dismissed {
            let hierarchy = XCTAttachment(string: app.debugDescription)
            hierarchy.name = "Native share cancellation failure hierarchy"
            hierarchy.lifetime = .keepAlways
            add(hierarchy)
            capture("Native share cancellation failed")
        }
        XCTAssertTrue(dismissed, "Dismiss the activity UI before continuing its parent task")
        // Checking the child share sheet disappeared is not sufficient: the parent
        // Share Build task must remain open, proving cancellation did not dismiss both layers.
        XCTAssertTrue(app.navigationBars["Share Build"].waitForExistence(timeout: 5),
                      "Canceling system sharing must preserve the Share Build task")
    }

    // Dismiss the iPad system activity popover using the existing native dismissal strategy.
    private func dismissActivityPopover(using region: XCUIElement) {
        let popover = app.popovers.containing(.other, identifier: "ActivityListView").firstMatch
        // Wait for the expected native element before interacting, so transition timing is not mistaken for
        // readiness.
        XCTAssertTrue(popover.waitForExistence(timeout: 5))
        let screen = app.frame
        let bounds = region.frame.intersection(screen)
        let covered = popover.frame.intersection(bounds)
        XCTAssertFalse(bounds.isEmpty)
        XCTAssertFalse(covered.isEmpty)
        // The full-screen AX dismissal rectangle overlaps the popover and
        // underlying actions. Use the containing task's inert native title,
        // checking its actual position instead of tapping another control.
        let title = app.navigationBars["Share Build"].staticTexts["Share Build"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        let titleFrame = title.frame
        XCTAssertFalse(titleFrame.isEmpty)
        let point = CGPoint(x: titleFrame.midX, y: titleFrame.midY)
        XCTAssertTrue(bounds.contains(point))
        XCTAssertFalse(covered.contains(point))
        print("NATIVE ACTIVITY DISMISS: region=\(bounds), popover=\(covered), point=\(point)")
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: point.x - screen.minX, dy: point.y - screen.minY)).tap()
    }

    private func selectCPU() {
        // Use the same logical section access a person can use at large text.
        jump(to: "Components")
        // Look up an element in the accessibility tree; a query alone does not prove that it exists or is
        // tappable.
        let choose = app.buttons["Choose Processor"].firstMatch
        reveal(choose)
        choose.tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Ryzen 5 7600")).firstMatch.tap()
    }

    private func fixture(name: String = "Shared fixture", version: Int = 1) throws -> URL {
        let object: [String: Any] = [
            "format": "com.red-apps.red-computing.build", "version": version,
            "sourceAppVersion": "test", "exportedAt": "2026-12-05T00:00:00Z", "name": name,
            "components": [
                ["category": "gpu", "product": ["namespace": "com.red-apps.red-computing.catalog", "id": "4070s"]],
                ["category": "cooling", "product": ["namespace": "future.example", "id": "COOLER-1"], "nameHint": "Future cooler"]
            ],
            "optionalFutureField": ["retain": true]
        ]
        // Give this fixture a fresh identity instead of depending on an existing persisted record.
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("redbuild")
        try JSONSerialization.data(withJSONObject: object).write(to: url)
        files.append(url)
        return url
    }

    // Verify the scenario: empty Sharing And File Picker Cancellation.
    func testEmptySharingAndFilePickerCancellation() throws {
        // Launch the installed app using the arguments and test-workspace configuration prepared for this
        // case.
        app.launch()
        // Look up an element in the accessibility tree; a query alone does not prove that it exists or is
        // tappable.
        let share = app.buttons["Share Current Configuration"]
        reveal(share)
        share.tap()
        // Wait for the expected native element before interacting, so transition timing is not mistaken for
        // readiness.
        XCTAssertTrue(app.staticTexts["Choose a component first"].waitForExistence(timeout: 5))
        app.navigationBars.buttons["Done"].tap()
        let importer = app.buttons["Import Build"]
        reveal(importer)
        importer.tap()
        let cancelLabel = NSPredicate(format: "label == %@ OR label == %@", "Cancel", "Close")
        let cancelButton = app.buttons.matching(cancelLabel).firstMatch
        // Native Files took about 12 seconds to render in isolated captures.
        // Wait for an actionable button, with headroom for simulator startup.
        let buttonReady = cancelButton.wait(for: \.isHittable, toEqual: true, timeout: 30)
        // Some native presentations expose the control as Other instead.
        let otherCancel = app.descendants(matching: .any).matching(cancelLabel).firstMatch
        let cancel = buttonReady ? cancelButton : otherCancel
        let canCancel = buttonReady || (otherCancel.exists && otherCancel.isHittable)
        capture("Native file importer")
        if canCancel {
            cancel.tap()
            XCTAssertTrue(cancel.waitForNonExistence(timeout: 5))
        } else if app.frame.width > 600 {
            // Controlled portrait iPad fixture: Files is fullscreen and its
            // remote AX Cancel frame can be absent/incorrect. The retained
            // native screenshot places its visible close control here.
            app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: 32, dy: 64)).tap()
        } else {
            XCTFail("The native Files picker did not expose its cancellation control. Inspect the retained screenshot before attributing this to app data or navigation.")
            return
        }
        XCTAssertTrue(share.waitForExistence(timeout: 5))
        reveal(importer)
        // Require that the native element can actually receive interaction, not merely that its label
        // exists in the tree.
        XCTAssertTrue(importer.isHittable)
        XCTAssertFalse(app.buttons["confirmBuildImport"].exists)
    }

    // Verify the scenario: current Summary Copy And Native Share Sheets.
    func testCurrentSummaryCopyAndNativeShareSheets() throws {
        // Launch the installed app using the arguments and test-workspace configuration prepared for this
        // case.
        app.launch()
        selectCPU()
        jump(to: "Saved Builds")
        // Look up an element in the accessibility tree; a query alone does not prove that it exists or is
        // tappable.
        let share = app.buttons["Share Current Configuration"]
        reveal(share)
        share.tap()
        let summary = app.staticTexts["shareSummaryPreview"]
        // Wait for the expected native element before interacting, so transition timing is not mistaken for
        // readiness.
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        XCTAssertTrue(summary.label.contains("Ryzen 5 7600"))
        XCTAssertTrue(summary.label.contains("Not selected"))
        let copy = app.buttons["Copy Summary"]
        reveal(copy)
        copy.tap()
        XCTAssertTrue(app.staticTexts["summaryCopied"].waitForExistence(timeout: 5))
        let editable = app.buttons["shareEditableBuild"]
        XCTAssertTrue(editable.waitForExistence(timeout: 8))
        reveal(editable)
        editable.tap()
        dismissNativeShareSheet("Native editable build share sheet")
        let textShare = app.buttons["Share Summary"]
        reveal(textShare)
        textShare.tap()
        dismissNativeShareSheet("Native summary share sheet")
        let done = app.navigationBars.buttons["Done"]
        reveal(done)
        done.tap()
        let selected = app.buttons["Ryzen 5 7600"].firstMatch
        reveal(selected)
        XCTAssertTrue(selected.exists)
    }

    // Verify the scenario: incoming Cold Warm Confirm Cancel And Process Relaunch.
    func testIncomingColdWarmConfirmCancelAndProcessRelaunch() throws {
        let url = try fixture()
        app.open(url)
        // Look up an element in the accessibility tree; a query alone does not prove that it exists or is
        // tappable.
        let confirm = app.buttons["confirmBuildImport"]
        // Wait for the expected native element before interacting, so transition timing is not mistaken for
        // readiness.
        XCTAssertTrue(confirm.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["importSummaryPreview"].label.contains("Unsupported category: cooling"))
        capture("Incoming build preview before confirmation")
        app.buttons["Cancel"].firstMatch.tap()
        // Launch the installed app using the arguments and test-workspace configuration prepared for this
        // case.
        app.launch()
        selectCPU()
        app.open(url)
        XCTAssertTrue(confirm.waitForExistence(timeout: 8))
        let nameField = app.descendants(matching: .any)["importBuildName"].firstMatch
        XCTAssertEqual(nameField.label, "Build name")
        nameField.tap()
        nameField.typeText(" edited")
        let importedName = try XCTUnwrap(nameField.value as? String).trimmingCharacters(in: .whitespacesAndNewlines)
        XCTAssertNotEqual(importedName, "Shared fixture")
        reveal(confirm)
        confirm.tap()
        XCTAssertTrue(app.staticTexts["importSucceeded"].waitForExistence(timeout: 8))
        capture("Independent import committed")
        app.navigationBars.buttons["Done"].firstMatch.tap()
        let saved = app.buttons["Open saved build \(importedName)"]
        reveal(saved)
        XCTAssertTrue(saved.exists)
        XCTAssertEqual(app.buttons.matching(identifier: "Open saved build \(importedName)").count, 1)
        let savedShare = app.buttons["Share saved build \(importedName)"]
        reveal(savedShare)
        savedShare.tap()
        let savedSummary = app.staticTexts["shareSummaryPreview"]
        XCTAssertTrue(savedSummary.waitForExistence(timeout: 5))
        XCTAssertTrue(savedSummary.label.contains("GeForce RTX 4070 SUPER"))
        XCTAssertTrue(savedSummary.label.contains("Processor: Not selected"))
        let titleField = app.descendants(matching: .any)["shareTitle"].firstMatch
        XCTAssertEqual(titleField.label, "Share title")
        titleField.tap()
        titleField.typeText(" export")
        XCTAssertTrue(savedSummary.label.contains("export"))
        XCTAssertEqual(app.switches["Include product source links in summary"].firstMatch.value as? String, "0")
        app.navigationBars.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(saved.exists)
        let selected = app.buttons["Ryzen 5 7600"].firstMatch
        reveal(selected)
        XCTAssertTrue(selected.exists)
        // End the process; persisted fixture files remain separate from the process’s in-memory state.
        app.terminate()
        app.launch()
        reveal(saved)
        XCTAssertTrue(saved.exists)
        saved.tap()
        let discard = app.buttons["Discard Changes"]
        XCTAssertTrue(discard.waitForExistence(timeout: 5))
        discard.tap()
        let gpu = app.buttons["GeForce RTX 4070 SUPER"].firstMatch
        reveal(gpu)
        XCTAssertTrue(gpu.exists)
        let retained = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Retained transfer information")).firstMatch
        reveal(retained)
        XCTAssertTrue(retained.exists)
    }

    // Verify the scenario: open Imported Build From Another Tab Protects Draft.
    func testOpenImportedBuildFromAnotherTabProtectsDraft() throws {
        // Launch the installed app using the arguments and test-workspace configuration prepared for this
        // case.
        app.launch()
        selectCPU()
        jump(to: "Components")
        // Look up an element in the accessibility tree; a query alone does not prove that it exists or is
        // tappable.
        let browse = app.buttons["Browse CPU options and compatibility"]
        reveal(browse)
        browse.tap()
        // Wait for the expected native element before interacting, so transition timing is not mistaken for
        // readiness.
        XCTAssertTrue(app.navigationBars["Processor"].waitForExistence(timeout: 5))
        app.buttons["Compare"].firstMatch.tap()
        app.open(try fixture())
        let confirm = app.buttons["confirmBuildImport"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 8))
        confirm.tap()
        XCTAssertTrue(app.staticTexts["importSucceeded"].waitForExistence(timeout: 8))
        app.buttons["Open Imported Build"].tap()
        let discard = app.buttons["Discard Changes"]
        XCTAssertTrue(discard.waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["My Builds"].firstMatch.isSelected)
        let cancel = app.buttons["Cancel"].firstMatch
        if cancel.exists { cancel.tap() }
        else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.15)).tap() }
        XCTAssertTrue(discard.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["My Builds"].waitForExistence(timeout: 5),
                      "Explicit Open Imported Build must reveal the editor, not a retained component browser")
        XCTAssertFalse(app.navigationBars["Processor"].exists)
        // Require that the native element can actually receive interaction, not merely that its label
        // exists in the tree.
        XCTAssertTrue(app.buttons["buildSectionJump"].isHittable)
        let selected = app.buttons["Ryzen 5 7600"].firstMatch
        reveal(selected)
        XCTAssertTrue(selected.exists)
        capture("Open imported build reveals editor and protects dirty draft from another tab")
    }

    // Verify the scenario: unsupported Incoming File Does Not Change Workspace.
    func testUnsupportedIncomingFileDoesNotChangeWorkspace() throws {
        // Launch the installed app using the arguments and test-workspace configuration prepared for this
        // case.
        app.launch()
        selectCPU()
        let url = try fixture(version: 999)
        app.open(url)
        let message = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "newer format")).firstMatch
        // Wait for the expected native element before interacting, so transition timing is not mistaken for
        // readiness.
        XCTAssertTrue(message.waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["confirmBuildImport"].exists)
        app.buttons["Dismiss Message"].tap()
        // Look up an element in the accessibility tree; a query alone does not prove that it exists or is
        // tappable.
        let selected = app.buttons["Ryzen 5 7600"].firstMatch
        reveal(selected)
        XCTAssertTrue(selected.exists)
    }

    // Verify the scenario: largest Text Share And Import Preview.
    func testLargestTextShareAndImportPreview() throws {
        // Supply arguments for the next app launch; changing this array does not reconfigure an already
        // running process.
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        // Launch the installed app using the arguments and test-workspace configuration prepared for this
        // case.
        app.launch()
        selectCPU()
        jump(to: "Saved Builds")
        // Look up an element in the accessibility tree; a query alone does not prove that it exists or is
        // tappable.
        let share = app.buttons["Share Current Configuration"]
        reveal(share)
        share.tap()
        let copy = app.buttons["Copy Summary"]
        reveal(copy)
        XCTAssertGreaterThanOrEqual(copy.frame.height, 44)
        copy.tap()
        capture("Largest text share preview")
        let done = app.navigationBars.buttons["Done"]
        reveal(done)
        done.tap()
        let url = try fixture(name: String(repeating: "A long Unicode café build ", count: 5))
        app.open(url)
        let confirm = app.buttons["confirmBuildImport"]
        reveal(confirm)
        XCTAssertGreaterThanOrEqual(confirm.frame.height, 44)
        capture("Largest text import preview")
        app.buttons["Cancel"].firstMatch.tap()
    }
}
