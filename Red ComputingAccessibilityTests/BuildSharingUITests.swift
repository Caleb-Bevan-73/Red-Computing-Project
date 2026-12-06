import XCTest
import XCUIAutomation

@MainActor
final class BuildSharingUITests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "com.red-apps.red-computing")
    private var files: [URL] = []

    override func setUpWithError() throws {
        continueAfterFailure = false
        let device = ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] ?? ""
        try XCTSkipUnless(device.contains("Red Computing Accessibility "), "Disposable simulators only.")
        app.launchEnvironment["RED_COMPUTING_TEST_WORKSPACE"] = UUID().uuidString
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
    }

    override func tearDownWithError() throws {
        app.terminate()
        for url in files { try? FileManager.default.removeItem(at: url) }
    }

    private func reveal(_ element: XCUIElement) {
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
            start.press(forDuration: 0.05, thenDragTo: end)
        }
        XCTFail("The control could not be fully exposed: \(element.label)")
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func selectCPU() {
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
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("redbuild")
        try JSONSerialization.data(withJSONObject: object).write(to: url)
        files.append(url)
        return url
    }

    func testEmptySharingAndFilePickerCancellation() throws {
        app.launch()
        let share = app.buttons["Share Current Configuration"]
        reveal(share)
        share.tap()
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
        XCTAssertTrue(importer.isHittable)
        XCTAssertFalse(app.buttons["confirmBuildImport"].exists)
    }

    func testCurrentSummaryCopyAndNativeShareSheets() throws {
        app.launch()
        selectCPU()
        let share = app.buttons["Share Current Configuration"]
        reveal(share)
        share.tap()
        let summary = app.staticTexts["shareSummaryPreview"]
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
        let close = app.buttons["Close"].firstMatch
        // Remote system sharing controls are not always exposed in the app query.
        // Capture the whole screen for review, and exercise native cancellation.
        let canCloseFile = close.waitForExistence(timeout: 5)
        capture("Native editable build share sheet")
        if canCloseFile { close.tap() }
        else { app.swipeDown() }
        let textShare = app.buttons["Share Summary"]
        reveal(textShare)
        textShare.tap()
        let canCloseSummary = close.waitForExistence(timeout: 5)
        capture("Native summary share sheet")
        if canCloseSummary { close.tap() }
        else { app.swipeDown() }
        let done = app.navigationBars.buttons["Done"]
        reveal(done)
        done.tap()
        let selected = app.buttons["Ryzen 5 7600"].firstMatch
        reveal(selected)
        XCTAssertTrue(selected.exists)
    }

    func testIncomingColdWarmConfirmCancelAndProcessRelaunch() throws {
        let url = try fixture()
        app.open(url)
        let confirm = app.buttons["confirmBuildImport"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["importSummaryPreview"].label.contains("Unsupported category: cooling"))
        capture("Incoming build preview before confirmation")
        app.buttons["Cancel"].firstMatch.tap()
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
        XCTAssertEqual(app.switches["Include manufacturer links in summary"].firstMatch.value as? String, "0")
        app.navigationBars.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(saved.exists)
        let selected = app.buttons["Ryzen 5 7600"].firstMatch
        reveal(selected)
        XCTAssertTrue(selected.exists)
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

    func testOpenImportedBuildFromAnotherTabProtectsDraft() throws {
        app.launch()
        selectCPU()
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
        let selected = app.buttons["Ryzen 5 7600"].firstMatch
        reveal(selected)
        XCTAssertTrue(selected.exists)
        capture("Open imported build protects dirty draft from another tab")
    }

    func testUnsupportedIncomingFileDoesNotChangeWorkspace() throws {
        app.launch()
        selectCPU()
        let url = try fixture(version: 999)
        app.open(url)
        let message = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "newer format")).firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["confirmBuildImport"].exists)
        app.buttons["Dismiss Message"].tap()
        let selected = app.buttons["Ryzen 5 7600"].firstMatch
        reveal(selected)
        XCTAssertTrue(selected.exists)
    }

    func testLargestTextShareAndImportPreview() throws {
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        selectCPU()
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
