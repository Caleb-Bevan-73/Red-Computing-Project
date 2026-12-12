// Exercises welcome, tour, and guided-build flows using isolated app state.
// Reading these checks: OnboardingUITests keeps its fixtures and expected outcomes together.
// Each case sets up its own scenario, performs the operation, then asserts the promised behavior.

import XCTest
import XCUIAutomation

@MainActor
final class OnboardingUITests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "com.red-apps.red-computing")
    private var usesDisposableDevice = false

    // Require the disposable-device test environment and prepare this case’s isolated launch configuration.
    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipUnless((ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] ?? "").contains("Red Computing Accessibility "), "Disposable simulators only.")
        usesDisposableDevice = true
        // Configure the next test launch without editing the app’s normal scheme environment.
        app.launchEnvironment["RED_COMPUTING_TEST_WORKSPACE"] = UUID().uuidString
        app.launchEnvironment["RED_COMPUTING_TEST_ONBOARDING"] = "enabled"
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

    // Use the helper’s bounded native scrolling and exposure checks before the caller interacts with this
    // target.
    private func reveal(_ element: XCUIElement) {
        guard element.waitForExistence(timeout: 8) else {
            XCTFail("Missing \(element)")
            return
        }
        for _ in 0..<35 {
            let frame = element.frame
            let match = element.identifier.isEmpty
                ? NSPredicate(format: "label == %@", element.label)
                : NSPredicate(format: "identifier == %@", element.identifier)
            let ancestors = app.scrollViews.containing(match).allElementsBoundByIndex
            // Native toolbar/dialog/naming-footer actions are outside the scroll view.
            // Dragging the content cannot expose these controls and can dismiss a sheet.
            if ancestors.isEmpty, element.isHittable { return }
            let scroll = ancestors.first(where: { $0.identifier == "onboardingScroll" })
                ?? ancestors.first(where: { $0.isHittable }) ?? ancestors.last
            var viewport = (scroll?.frame ?? app.frame).intersection(app.frame)
            if ancestors.contains(where: { $0.identifier == "onboardingScroll" }) {
                let header = app.navigationBars.matching(identifier: "Getting Started").allElementsBoundByIndex.first(where: { $0.isHittable })
                // Look up an element in the accessibility tree; a query alone does not prove that it exists
                // or is tappable.
                let skip = app.buttons["onboardingExit"]
                let top = header.map { max(viewport.minY, $0.frame.maxY + 4) } ?? viewport.minY
                let bottom = skip.exists ? min(viewport.maxY, skip.frame.minY - 8) : viewport.maxY
                viewport = CGRect(x: viewport.minX, y: top, width: viewport.width, height: max(0, bottom - top))
            }
            if app.keyboards.firstMatch.exists {
                viewport = viewport.intersection(CGRect(x: app.frame.minX, y: app.frame.minY,
                    width: app.frame.width, height: app.keyboards.firstMatch.frame.minY - app.frame.minY))
            }
            if element.isHittable && viewport.contains(frame) { return }
            guard !viewport.isEmpty, viewport.height > 50 else { break }
            let displacement = min(max(viewport.midY - frame.midY, -viewport.height * 0.6), viewport.height * 0.6)
            let startY = displacement > 0 ? viewport.minY + viewport.height * 0.25 : viewport.maxY - viewport.height * 0.25
            let origin = app.coordinate(withNormalizedOffset: .zero)
            let x = viewport.minX + min(40, viewport.width * 0.15)
            origin.withOffset(CGVector(dx: x, dy: startY)).press(forDuration: 0.01,
                thenDragTo: origin.withOffset(CGVector(dx: x, dy: startY + displacement)),
                withVelocity: .slow, thenHoldForDuration: 0.1)
        }
        capture("Unreachable control \(element.label)")
        print(app.debugDescription)
        XCTFail("Could not expose \(element.label)")
    }
    // Run the existing visibility checks before invoking a native tap, rather than treating a matching
    // label as sufficient.
    private func tap(_ label: String) {
        let tour = app.scrollViews["onboardingScroll"]
        let button = tour.exists && tour.buttons[label].exists
            ? tour.buttons[label].firstMatch : app.buttons[label].firstMatch
        reveal(button)
        button.tap()
    }
    // Keep actual native screenshot evidence with the test result so a later failure can be inspected.
    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot()); attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
    // Reach Getting Started through the actual Learn navigation route.
    private func openGettingStarted() {
        app.buttons["Learn"].firstMatch.tap()
        // Learn retains its navigation stack when switching tabs. Reuse an already
        // open help page rather than querying its covered parent toolbar button.
        if app.buttons["Replay Tour"].exists || app.buttons["Return to Guided Build"].exists { return }
        let help = app.navigationBars.buttons["Getting Started"]
        // Wait for the expected native element before interacting, so transition timing is not mistaken for
        // readiness.
        XCTAssertTrue(help.waitForExistence(timeout: 5))
        help.tap()
    }
    // Use the existing introduction controls to reach the tour instead of forcing presentation state.
    private func enterTour() {
        let started = ContinuousClock.now
        // Launch the installed app using the arguments and test-workspace configuration prepared for this
        // case.
        app.launch()
        print("ONBOARDING_FIRST_LAUNCH_AUTOMATION_SECONDS \(started.duration(to: .now))")
        if app.launchEnvironment["RED_COMPUTING_TEST_REDUCE_MOTION"] == "enabled" {
            // Static fixture has no timer; immediate Skip is deterministic and testable.
            XCTAssertTrue(app.buttons["Skip Intro"].waitForExistence(timeout: 8))
            capture("Reduce Motion static welcome")
            app.buttons["Skip Intro"].tap()
        }
        // Normal motion completes naturally; never race a disappearing Skip label.
        XCTAssertTrue(app.staticTexts["Your parts. Your decisions."].waitForExistence(timeout: 8))
    }
    // Follow the native onboarding path to the guided build so eligibility and dismissal behavior are
    // exercised.
    private func reachGuide() {
        enterTour()
        for _ in 0..<4 { tap("Continue") }
        tap("Start Guided Build")
        tap("Use Current Empty Draft")
        // Wait for the expected native element before interacting, so transition timing is not mistaken for
        // readiness.
        XCTAssertTrue(app.staticTexts["Choose a component"].waitForExistence(timeout: 8))
    }
    // Advance the existing guided flow to its save step before testing naming or completion.
    private func reachSaveLesson() {
        tap("Skip step"); tap("Skip step"); tap("Next Lesson")
        // Wait for the expected native element before interacting, so transition timing is not mistaken for
        // readiness.
        XCTAssertTrue(app.staticTexts["Give your build a name"].waitForExistence(timeout: 5))
    }
    private func name(_ text: String) {
        let field = app.descendants(matching: .any)["buildNameField"].firstMatch
        reveal(field); field.tap(); field.typeText(text)
        XCTAssertEqual(field.value as? String, text)
    }

    // Verify the scenario: welcome Tour Real Build Named Save Relaunch And Second Build.
    func testWelcomeTourRealBuildNamedSaveRelaunchAndSecondBuild() throws {
        reachGuide()
        tap("Browse CPU options and compatibility")
        let select = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Select ")).firstMatch
        reveal(select)
        let selectedName = String(select.label.dropFirst("Select ".count))
        select.tap()
        // Wait for the expected native element before interacting, so transition timing is not mistaken for
        // readiness.
        XCTAssertTrue(app.staticTexts["Selected"].waitForExistence(timeout: 5))
        capture("Onboarding actual selected component")
        app.navigationBars.buttons.firstMatch.tap()
        tap("Next Lesson")
        tap("Browse GPU options and compatibility")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "One Graphics card per build")).firstMatch.waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        tap("Next Lesson"); tap("Next Lesson")
        tap("Name and Save Build")
        name("Onboarding Verification Build")
        tap("submitBuildName")
        XCTAssertTrue(app.staticTexts["Your build is saved"].waitForExistence(timeout: 10))
        capture("Onboarding committed named build")
        tap("View My Build")
        // End the process; persisted fixture files remain separate from the process’s in-memory state.
        app.terminate()
        let returningStarted = ContinuousClock.now
        // Launch the installed app using the arguments and test-workspace configuration prepared for this
        // case.
        app.launch()
        print("ONBOARDING_RETURNING_LAUNCH_AUTOMATION_SECONDS \(returningStarted.duration(to: .now))")
        XCTAssertFalse(app.buttons["Skip Intro"].waitForExistence(timeout: 2))
        tap("Open saved build Onboarding Verification Build")
        XCTAssertTrue(app.staticTexts["buildOperationStatus"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons[selectedName].waitForExistence(timeout: 8), "Saved component must reopen unchanged")
        capture("Ordinary saved build reopened after process relaunch")
        tap("New Build")
        tap("Save")
        name("Ordinary Second Build")
        tap("submitBuildName")
        XCTAssertTrue(app.buttons["Open saved build Ordinary Second Build"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["Open saved build Onboarding Verification Build"].exists)
    }

    // Verify the scenario: skip Replay Media And Background Do Not Create Builds.
    func testSkipReplayMediaAndBackgroundDoNotCreateBuilds() throws {
        enterTour()
        tap("Play demonstration")
        // Wait for the expected native element before interacting, so transition timing is not mistaken for
        // readiness.
        XCTAssertTrue(app.staticTexts["Playing silently"].waitForExistence(timeout: 5))
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(app.staticTexts["Playback paused"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Pause demonstration"].isEnabled)
        tap("Replay demonstration")
        tap("onboardingExit")
        app.terminate(); app.launch()
        XCTAssertFalse(app.buttons["Skip Intro"].waitForExistence(timeout: 2))
        openGettingStarted()
        tap("Replay Tour")
        XCTAssertTrue(app.staticTexts["Your parts. Your decisions."].waitForExistence(timeout: 8))
        tap("onboardingExit")
        app.buttons["My Builds"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["No saved builds yet. Save a name for your current configuration—even if you haven’t chosen every part."].exists)
    }

    // Verify the scenario: canceled Naming Exit Resume And Dirty Start New Protection.
    func testCanceledNamingExitResumeAndDirtyStartNewProtection() throws {
        reachGuide()
        tap("Choose Processor")
        let choice = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Ryzen")).firstMatch
        // Wait for the expected native element before interacting, so transition timing is not mistaken for
        // readiness.
        XCTAssertTrue(choice.waitForExistence(timeout: 5)); choice.tap()
        reachSaveLesson()
        tap("Browse CPU options and compatibility")
        openGettingStarted()
        tap("Return to Guided Build")
        XCTAssertFalse(app.navigationBars["Processor"].exists, "Returning to active guidance must reveal the editor")
        XCTAssertTrue(app.staticTexts["Give your build a name"].waitForExistence(timeout: 5))
        tap("Name and Save Build"); name("Canceled name"); tap("cancelBuildName")
        XCTAssertFalse(app.staticTexts["Your build is saved"].exists)
        tap("Exit guide")
        tap("Browse CPU options and compatibility")
        openGettingStarted()
        tap("Resume Guide")
        XCTAssertFalse(app.navigationBars["Processor"].exists, "Resuming guidance must reveal the editor")
        XCTAssertTrue(app.staticTexts["Give your build a name"].waitForExistence(timeout: 5))
        tap("Exit guide")
        tap("openCompareTab")
        openGettingStarted()
        tap("Replay Tour")
        XCTAssertTrue(app.staticTexts["Your parts. Your decisions."].waitForExistence(timeout: 8))
        for _ in 0..<4 { tap("Continue") }
        tap("Start Guided Build"); tap("Start New Build")
        // Look up an element in the accessibility tree; a query alone does not prove that it exists or is
        // tappable.
        let protectedSwitch = app.buttons["Save and Continue"]
        XCTAssertTrue(protectedSwitch.waitForExistence(timeout: 5))
        if app.buttons["Cancel"].exists { app.buttons["Cancel"].tap() }
        else {
            // Native popover confirmation uses outside dismissal as cancellation.
            XCTAssertTrue(app.otherElements["PopoverDismissRegion"].exists)
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.15)).tap()
        }
        XCTAssertTrue(protectedSwitch.waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Choose a component"].exists)
        XCTAssertFalse(app.buttons["Choose Processor"].exists)
        XCTAssertTrue(app.buttons["Ryzen 5 7600"].firstMatch.exists)
        capture("Canceled protected guide start preserves real CPU")
    }

    // Verify the scenario: failed Storage Does Not Offer Automatic Onboarding.
    func testFailedStorageDoesNotOfferAutomaticOnboarding() throws {
        // Configure the next test launch without editing the app’s normal scheme environment.
        app.launchEnvironment["RED_COMPUTING_STORAGE_FIXTURE"] = "unreadable"
        // Launch the installed app using the arguments and test-workspace configuration prepared for this
        // case.
        app.launch()
        XCTAssertFalse(app.buttons["Skip Intro"].waitForExistence(timeout: 3))
        // Wait for the expected native element before interacting, so transition timing is not mistaken for
        // readiness.
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Could not load saved builds")).firstMatch.waitForExistence(timeout: 8))
    }

    // Verify the scenario: large Text Tour And Keyboard Naming.
    func testLargeTextTourAndKeyboardNaming() throws {
        // Supply arguments for the next app launch; changing this array does not reconfigure an already
        // running process.
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        // Configure the next test launch without editing the app’s normal scheme environment.
        app.launchEnvironment["RED_COMPUTING_TEST_REDUCE_MOTION"] = "enabled"
        reachGuide()
        capture("Large text guided build")
        reachSaveLesson(); tap("Name and Save Build")
        name("Large Text Build")
        let keyboard = app.keyboards.firstMatch
        // Wait for the expected native element before interacting, so transition timing is not mistaken for
        // readiness.
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        let visibleKeyboard = keyboard.frame.intersection(app.frame)
        print("ONBOARDING_NAMING_KEYBOARD_FRAME \(keyboard.frame); visible \(visibleKeyboard)")
        if visibleKeyboard.height < 100 {
            capture("Naming keyboard is not visibly presented")
            print(app.debugDescription)
        }
        XCTAssertGreaterThanOrEqual(visibleKeyboard.height, 100, "A zero-height keyboard element does not prove onscreen input")
        XCTAssertGreaterThanOrEqual(visibleKeyboard.width, 100)
        for action in [app.buttons["submitBuildName"], app.buttons["cancelBuildName"]] {
            // Require that the native element can actually receive interaction, not merely that its label
            // exists in the tree.
            XCTAssertTrue(action.isHittable)
            XCTAssertLessThanOrEqual(action.frame.maxY, keyboard.frame.minY)
            XCTAssertGreaterThanOrEqual(action.frame.height, 44)
        }
        capture("Large text naming with keyboard")
        tap("submitBuildName")
        XCTAssertTrue(app.staticTexts["Your build is saved"].waitForExistence(timeout: 10))
    }
    // Verify the scenario: failed Guided Save Retains Name And Completes Only After Retry.
    func testFailedGuidedSaveRetainsNameAndCompletesOnlyAfterRetry() throws {
        reachGuide(); reachSaveLesson(); tap("Exit guide")
        // End the process; persisted fixture files remain separate from the process’s in-memory state.
        app.terminate()
        // Configure the next test launch without editing the app’s normal scheme environment.
        app.launchEnvironment["RED_COMPUTING_STORAGE_FIXTURE"] = "writeFailureOnce"
        // Launch the installed app using the arguments and test-workspace configuration prepared for this
        // case.
        app.launch()
        openGettingStarted(); tap("Resume Guide")
        tap("Name and Save Build"); name("Retried Guided Build")
        tap("submitBuildName")
        let error = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Could not complete the operation")).firstMatch
        // Wait for the expected native element before interacting, so transition timing is not mistaken for
        // readiness.
        XCTAssertTrue(error.waitForExistence(timeout: 8))
        let field = app.descendants(matching: .any)["buildNameField"].firstMatch
        XCTAssertEqual(field.value as? String, "Retried Guided Build")
        XCTAssertFalse(app.staticTexts["Your build is saved"].exists)
        capture("Guided save failure retains entered name")
        tap("submitBuildName")
        XCTAssertTrue(app.staticTexts["Your build is saved"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.buttons.matching(identifier: "Open saved build Retried Guided Build").count, 1)
    }

}
