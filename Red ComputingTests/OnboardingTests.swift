// Checks introduction eligibility and guidance progress against real workspace operations.
// Reading these checks: OnboardingTests keeps its fixtures and expected outcomes together.
// Each case sets up its own scenario, performs the operation, then asserts the promised behavior.

import Foundation
import Testing
import UIKit
import AVFoundation
@testable import Red_Computing

@MainActor
private final class MemoryOnboardingSettings: OnboardingProgressStoring {
    var progress = OnboardingProgress()
    var failWrites = false
    func load() -> OnboardingProgress { progress }
    func save(_ progress: OnboardingProgress) throws {
        if failWrites { throw BuildStoreError.writeFailed }
        self.progress = progress
    }
}

@MainActor
struct OnboardingTests {
    private func context(fresh: Bool = true) async -> (MemoryBuildStore, MyBuildsViewModel, MemoryOnboardingSettings, OnboardingViewModel) {
        let store = MemoryBuildStore()
        store.newInstallation = fresh
        // Exercise the workspace owner with this fixture’s dependencies instead of editing real user work.
        let owner = MyBuildsViewModel(store: store, catalog: ComponentCatalog.parts)
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await owner.waitForIdle()
        let settings = MemoryOnboardingSettings()
        return (store, owner, settings, OnboardingViewModel(workspace: owner, settings: settings))
    }

    // Verify the scenario: eligibility Skip And Ordinary Relaunch Are Independent Of Build Data.
    @Test func eligibilitySkipAndOrdinaryRelaunchAreIndependentOfBuildData() async {
        let (_, owner, settings, guide) = await context()
        guide.evaluateEligibility()
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(guide.presentation == .welcome)
        #expect(settings.progress.introduction == .offered)
        guide.finishWelcome()
        guide.explore()
        #expect(settings.progress.introduction == .skipped)
        let next = OnboardingViewModel(workspace: owner, settings: settings)
        next.evaluateEligibility()
        #expect(next.presentation == nil)
        #expect(owner.configuration == BuildConfiguration() && owner.savedBuilds.isEmpty)
    }

    // Verify the scenario: returning Empty And Failed Loading Never Auto Present.
    @Test func returningEmptyAndFailedLoadingNeverAutoPresent() async {
        let (store, owner, settings, guide) = await context(fresh: false)
        guide.evaluateEligibility()
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(guide.presentation == nil && settings.progress.introduction == .returning)
        store.failReads = true
        // Exercise the workspace owner with this fixture’s dependencies instead of editing real user work.
        let blocked = MyBuildsViewModel(store: store, catalog: ComponentCatalog.parts)
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await blocked.waitForIdle()
        let blockedGuide = OnboardingViewModel(workspace: blocked, settings: MemoryOnboardingSettings())
        blockedGuide.evaluateEligibility()
        blockedGuide.requestGuide()
        #expect(blockedGuide.presentation == nil)
        #expect(owner.savedBuilds.isEmpty)
    }

    // Verify the scenario: replay Exit And Resume Preserve Dirty Work And Do Not Repeat Welcome On Version
    // Change.
    @Test func replayExitAndResumePreserveDirtyWorkAndDoNotRepeatWelcomeOnVersionChange() async {
        let (_, owner, settings, guide) = await context()
        owner.select("7600", for: .cpu)
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await owner.waitForIdle()
        let configuration = owner.configuration
        guide.showTour(includeWelcome: true)
        guide.finishWelcome()
        guide.requestGuide()
        guide.continueDraft()
        guide.moveLesson(1)
        guide.exitGuide()
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(owner.configuration == configuration && owner.savedBuilds.isEmpty)
        settings.progress.contentVersion = 999
        let resumed = OnboardingViewModel(workspace: owner, settings: settings)
        resumed.evaluateEligibility()
        #expect(resumed.presentation == nil)
        resumed.resumeGuide()
        #expect(resumed.lesson == .inspect && owner.configuration == configuration)
        resumed.exitGuide()
        resumed.showTour(includeWelcome: true)
        resumed.finishWelcome(); resumed.explore()
        #expect(settings.progress.introduction == .viewed)
    }

    // Verify the scenario: protected New Only Starts After Commit And Cancellation Cannot Start Later.
    @Test func protectedNewOnlyStartsAfterCommitAndCancellationCannotStartLater() async {
        let (store, owner, _, guide) = await context()
        owner.select("7600", for: .cpu)
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await owner.waitForIdle()
        guide.requestGuide()
        guide.startNewBuild()
        guide.presentationDidDismiss()
        // Record whether the required condition holds; a failed expectation identifies the regression.
        #expect(owner.showingUnsavedChanges && !guide.guideActive)
        owner.cancelSwitch()
        guide.consumeBuildOperation()
        #expect(!guide.guideActive && owner.configuration.cpuID == "7600")
        guide.requestGuide(); guide.startNewBuild(); guide.presentationDidDismiss()
        owner.saveAndContinue()
        owner.showingNamePrompt = false // Native swipe dismissal updates the binding first.
        owner.cancelNaming()
        guide.consumeBuildOperation()
        #expect(!guide.guideActive)
        owner.newBuild()
        owner.discardAndContinue()
        await owner.waitForIdle()
        guide.consumeBuildOperation()
        #expect(!guide.guideActive)
        guide.requestGuide()
        store.failWrites = true
        guide.startNewBuild()
        guide.presentationDidDismiss()
        await owner.waitForIdle()
        guide.consumeBuildOperation()
        #expect(!guide.guideActive)
        store.failWrites = false
        guide.requestGuide()
        guide.startNewBuild()
        guide.presentationDidDismiss()
        await owner.waitForIdle()
        guide.consumeBuildOperation()
        #expect(guide.guideActive && owner.configuration == BuildConfiguration())
    }

    // Verify the scenario: failed Canceled And Repeated Saves Cannot Falsely Finish Or Duplicate.
    @Test func failedCanceledAndRepeatedSavesCannotFalselyFinishOrDuplicate() async {
        let (store, owner, settings, guide) = await context()
        guide.continueDraft()
        owner.select("7600", for: .cpu)
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await owner.waitForIdle()
        while guide.lesson != .save { guide.moveLesson(1) }
        owner.save()
        owner.buildName = "My First Build"
        owner.cancelNaming()
        guide.consumeBuildOperation()
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(guide.guideActive && guide.completedBuild == nil)
        owner.save()
        owner.buildName = "My First Build"
        store.failWrites = true
        owner.submitName()
        await owner.waitForIdle()
        guide.consumeBuildOperation()
        #expect(owner.showingNamePrompt && owner.buildName == "My First Build")
        #expect(owner.configuration.cpuID == "7600" && owner.savedBuilds.isEmpty)
        #expect(guide.completedBuild == nil && settings.progress.guidedBuildID == nil)
        store.failWrites = false
        owner.submitName()
        owner.submitName()
        await owner.waitForIdle()
        guide.consumeBuildOperation()
        guide.consumeBuildOperation()
        #expect(owner.savedBuilds.count == 1 && guide.completedBuild?.name == "My First Build")
        #expect(settings.progress.guidedBuildID == owner.savedBuilds.first?.id)
        #expect(settings.progress.lesson == nil)
        // Exercise the workspace owner with this fixture’s dependencies instead of editing real user work.
        let reopened = MyBuildsViewModel(store: store, catalog: ComponentCatalog.parts)
        await reopened.waitForIdle()
        reopened.openBuild(owner.savedBuilds[0].id)
        await reopened.waitForIdle()
        #expect(reopened.configuration.cpuID == "7600")
    }

    // Verify the scenario: independent Copy Preserves Original And Selection Validation Stays Active.
    @Test func independentCopyPreservesOriginalAndSelectionValidationStaysActive() async {
        let (_, owner, _, guide) = await context()
        owner.select("7600", for: .cpu)
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await owner.waitForIdle()
        owner.save(); owner.buildName = "Original"; owner.submitName()
        await owner.waitForIdle()
        let original = owner.savedBuilds[0]
        guide.continueDraft()
        owner.select("tuf-z790-plus-wifi", for: .motherboard)
        // Record whether the required condition holds; a failed expectation identifies the regression.
        #expect(owner.configuration.motherboardID.isEmpty)
        owner.select("7800xt", for: .gpu)
        await owner.waitForIdle()
        while guide.lesson != .save { guide.moveLesson(1) }
        owner.saveAsNew(); owner.buildName = "Independent"; owner.submitName()
        await owner.waitForIdle()
        guide.consumeBuildOperation()
        #expect(owner.savedBuilds.count == 2 && owner.savedBuilds[0] == original)
        #expect(guide.completedBuild?.name == "Independent")
    }

    // Verify the scenario: unavailable Lessons And Settings Failure Stay Usable.
    @Test func unavailableLessonsAndSettingsFailureStayUsable() async {
        let store = MemoryBuildStore()
        store.recovery = WorkspaceRecovery(needsChoice: false)
        // Exercise the workspace owner with this fixture’s dependencies instead of editing real user work.
        let owner = MyBuildsViewModel(store: store, catalog: [])
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await owner.waitForIdle()
        let settings = MemoryOnboardingSettings()
        settings.progress.lesson = .inspect
        settings.failWrites = true
        let guide = OnboardingViewModel(workspace: owner, settings: settings)
        guide.resumeGuide()
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(guide.lesson == .understand && guide.lessons == [.understand, .save])
        #expect(guide.settingsError != nil && owner.savedBuilds.isEmpty)
        guide.moveLesson(1); guide.moveLesson(1)
        #expect(!guide.guideActive && guide.progress.lesson == .save && guide.completedBuild == nil)
    }

    // Verify the scenario: provenance Distinguishes Fresh Existing Empty And Legacy Empty Keys.
    @Test func provenanceDistinguishesFreshExistingEmptyAndLegacyEmptyKeys() async throws {
        // Create isolated workspace files for this scenario; the test owns their cleanup.
        let fixture = try WorkspaceTestFixture()
        // Run fixture cleanup when this scope exits, including an early exit caused by a thrown error.
        defer { fixture.cleanup() }
        let first = try await fixture.store().load()
        // Record whether the required condition holds; a failed expectation identifies the regression.
        #expect(first.isNewInstallation)
        let second = try await fixture.store().load()
        #expect(!second.isNewInstallation)
        let legacy = try WorkspaceTestFixture()
        defer { legacy.cleanup() }
        legacy.defaults.set("", forKey: "selectedCPU")
        let imported = try await legacy.store().load()
        #expect(!imported.isNewInstallation)
    }

    // Verify the scenario: bundled Media And Artwork Are Present And Playable.
    @Test func bundledMediaAndArtworkArePresentAndPlayable() async throws {
        // Record whether the required condition holds; a failed expectation identifies the regression.
        #expect(UIImage(named: "WelcomeTower") != nil)
        for page in OnboardingPage.pages {
            #expect(UIImage(named: page.image) != nil)
            if let video = page.video {
                // Require this prerequisite before continuing; failure stops the case rather than using
                // invalid setup data.
                let url = try #require(Bundle.main.url(forResource: video.resource, withExtension: "mp4"))
                #expect(try await AVURLAsset(url: url).load(.isPlayable))
            }
        }
    }

    // Verify the scenario: missing Corrupt Media And Playback Cleanup.
    @Test func missingCorruptMediaAndPlaybackCleanup() async throws {
        let playback = OnboardingPlaybackViewModel()
        await playback.prepare(url: nil)
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(playback.unavailable && playback.player == nil)
        // Give this fixture a fresh identity instead of depending on an existing persisted record.
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mp4")
        defer { try? FileManager.default.removeItem(at: url) }
        try Data("not a movie".utf8).write(to: url)
        await playback.prepare(url: url)
        #expect(playback.unavailable && playback.player == nil)
        if let valid = Bundle.main.url(forResource: "TourSelection", withExtension: "mp4") {
            await playback.prepare(url: valid)
            #expect(playback.player?.isMuted == true)
            playback.replay()
            playback.pause()
            #expect(playback.player?.rate == 0)
        }
        playback.release()
        #expect(playback.player == nil)
    }

    // Verify the scenario: save And Continue Is Not Guided Completion.
    @Test func saveAndContinueIsNotGuidedCompletion() async {
        let (_, owner, _, guide) = await context()
        guide.continueDraft()
        while guide.lesson != .save { guide.moveLesson(1) }
        owner.select("7600", for: .cpu)
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await owner.waitForIdle()
        owner.newBuild(); owner.saveAndContinue()
        owner.buildName = "Before Starting New"; owner.submitName()
        await owner.waitForIdle()
        guide.consumeBuildOperation()
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(owner.savedBuilds.count == 1 && owner.configuration == BuildConfiguration())
        #expect(guide.guideActive && guide.completedBuild == nil)
    }

    // Verify the scenario: settings Round Trip And Corruption Do Not Force Branding.
    @Test func settingsRoundTripAndCorruptionDoNotForceBranding() throws {
        // Give this fixture a fresh identity instead of depending on an existing persisted record.
        let suite = "OnboardingTests-" + UUID().uuidString
        // Require this prerequisite before continuing; failure stops the case rather than using invalid
        // setup data.
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = OnboardingSettings(defaults: defaults)
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(settings.load().introduction == .unseen)
        let progress = OnboardingProgress(contentVersion: 42, introduction: .viewed, lesson: .inspect, guidedBuildID: UUID())
        try settings.save(progress)
        #expect(settings.load() == progress)
        defaults.set(Data("corrupt".utf8), forKey: "onboarding.progress.v1")
        #expect(settings.load().introduction == .returning)
    }
    // Verify the scenario: next Requires Real Selection And Related Inspection While Skip Remains Optional.
    @Test func nextRequiresRealSelectionAndRelatedInspectionWhileSkipRemainsOptional() async {
        let (_, owner, _, guide) = await context()
        guide.continueDraft()
        guide.advanceLesson()
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(guide.lesson == .select && !guide.canAdvanceLesson)
        owner.select("7600", for: .cpu)
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await owner.waitForIdle()
        guide.advanceLesson()
        #expect(guide.lesson == .inspect && !guide.canAdvanceLesson)
        guide.didInspect(.cpu)
        #expect(!guide.canAdvanceLesson)
        guide.didInspect(.gpu)
        #expect(guide.canAdvanceLesson)
        guide.advanceLesson()
        #expect(guide.lesson == .understand)
        guide.moveLesson(1); guide.moveLesson(1)
        #expect(!guide.guideActive && guide.completedBuild == nil)
    }

    // Verify the scenario: other Presentations Preempt Tour And Discard Unsubmitted New Request.
    @Test func otherPresentationsPreemptTourAndDiscardUnsubmittedNewRequest() async {
        let (_, owner, _, guide) = await context()
        owner.select("7600", for: .cpu)
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await owner.waitForIdle()
        let configuration = owner.configuration
        guide.requestGuide(); guide.startNewBuild()
        guide.setExternalPresentationActive(true)
        guide.presentationDidDismiss()
        // Record whether the required condition holds; a failed expectation identifies the regression.
        #expect(!owner.showingUnsavedChanges && !guide.guideActive)
        guide.showTour()
        #expect(guide.presentation == nil)
        guide.setExternalPresentationActive(false)
        guide.showTour()
        #expect(guide.presentation == .tour && owner.configuration == configuration)
    }

}
