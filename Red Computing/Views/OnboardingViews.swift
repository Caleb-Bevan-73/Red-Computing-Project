// Composes the welcome, tour, and guided-build screens from onboarding presentation state.
// Compose the welcome, tour, guided step, and completion presentations.
// The onboarding view model owns eligibility and progression; these views own composition and focus.

import SwiftUI

struct OnboardingPresentationView: View {
    let onboarding: OnboardingViewModel
    var reducedMotionFixture = false
    // Scene lifecycle value used to react when the interface becomes inactive or active.
    @Environment(\.scenePhase) private var scenePhase
    // Accessibility focus used to bring the current reading or lesson heading to attention.
    @AccessibilityFocusState private var headingFocused: Bool

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        // Use the existing navigation container to own this task’s push history and native Back behavior.
        NavigationStack {
            // Provide a proxy for scrolling to identified content; the reader itself does not create the
            // scrollable container.
            ScrollViewReader { proxy in
                // Let content scroll through the available viewport instead of assuming it fits on one
                // screen.
                ScrollView {
                    // Arrange these child views vertically; the declared alignment and spacing control
                    // their shared layout.
                    VStack(alignment: .leading, spacing: 24) {
                        Color.clear.frame(height: 1).id("top")
                        switch onboarding.presentation {
                        case .welcome:
                            OnboardingWelcomeView(onboarding: onboarding, reducedMotionFixture: reducedMotionFixture)
                        case .tour:
                            let page = OnboardingPage.pages[onboarding.pageIndex]
                            // Display native text; its value comes from this composition or the model
                            // values passed into it.
                            Text("EXPLORE RED COMPUTING").font(.caption.bold()).foregroundStyle(WorkshopTheme.secondaryText)
                            Text(page.title).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                                // Bind assistive-technology focus to presentation state rather than
                                // changing the underlying data.
                                .accessibilityFocused($headingFocused)
                            Text(page.text).font(.body)
                            // A new page identity gives its media a fresh view lifetime, canceling the
                            // previous page's tasks and releasing that page's player.
                            OnboardingMediaView(page: page).id(page.id)
                            Text("Page \(onboarding.pageIndex + 1) of \(OnboardingPage.pages.count)")
                                .font(.subheadline).foregroundStyle(WorkshopTheme.secondaryText)
                            if onboarding.pageIndex == OnboardingPage.pages.count - 1 {
                                // Keep the activation closure separate from the label: constructing the
                                // view does not run the action.
                                Button("Start Guided Build", action: onboarding.requestGuide)
                                    // Apply the chosen control appearance while the enclosing button or
                                    // link retains its action.
                                    .buttonStyle(WorkshopButtonStyle(prominent: true))
                                Button("Explore on My Own", action: onboarding.explore)
                                    .buttonStyle(WorkshopButtonStyle())
                            } else {
                                Button("Continue") { onboarding.movePage(1) }
                                    .buttonStyle(WorkshopButtonStyle(prominent: true))
                            }
                            if onboarding.pageIndex > 0 {
                                Button("Back") { onboarding.movePage(-1) }.buttonStyle(WorkshopButtonStyle())
                            }
                        case .chooseDraft:
                            Text("Build something real.").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                                .accessibilityFocused($headingFocused)
                            Text("The guide uses your normal My Builds editor. Every choice is real. Exiting keeps edits under the app’s normal draft behavior; check its storage status.")
                            if onboarding.hasExistingWork {
                                Text("Your current work stays intact. Continue it, or choose Start New Build and decide what to do with unsaved changes.")
                            }
                            Button(onboarding.hasExistingWork ? "Continue Current Draft" : "Use Current Empty Draft") {
                                onboarding.continueDraft()
                            }.buttonStyle(WorkshopButtonStyle(prominent: true))
                            if onboarding.hasExistingWork {
                                Button("Start New Build", action: onboarding.startNewBuild).buttonStyle(WorkshopButtonStyle())
                            }
                            Button("Explore the App", action: onboarding.explore).buttonStyle(WorkshopButtonStyle())
                        case nil: EmptyView()
                        }
                    }
                    // Inset this view at this point in the modifier chain; modifier order affects the
                    // resulting layout.
                    .padding(24)
                    // Apply the declared size and alignment constraints at this point in the view’s
                    // modifier chain.
                    .frame(maxWidth: 760, alignment: .leading)
                    .frame(maxWidth: .infinity)
                }
                // Expose a stable automation identifier; this is separate from the user-facing VoiceOver
                // label.
                .accessibilityIdentifier("onboardingScroll")
                // Run the declared synchronization when this dependency changes; the layout continues to
                // describe current state.
                .onChange(of: onboarding.presentation, initial: true) {
                    proxy.scrollTo("top", anchor: .top)
                    headingFocused = true
                }
                .onChange(of: onboarding.pageIndex) {
                    proxy.scrollTo("top", anchor: .top)
                    headingFocused = true
                }
            }
            // Set the title exposed by the surrounding navigation container.
            .navigationTitle("Getting Started")
            .navigationBarTitleDisplayMode(.inline)
            // Bright instructional media must not reduce title contrast through the bar.
            .toolbarBackground(WorkshopTheme.cardBackground, for: .navigationBar)
            // Place the following actions in the system toolbar or keyboard toolbar using their declared
            // placements.
            .toolbarBackgroundVisibility(.visible, for: .navigationBar)
            .safeAreaInset(edge: .bottom) {
                Button(onboarding.presentation == .welcome ? "Skip Intro" : "Skip Tour") {
                    if onboarding.presentation == .welcome { onboarding.finishWelcome() }
                    else { onboarding.explore() }
                }
                .buttonStyle(WorkshopButtonStyle())
                .accessibilityIdentifier("onboardingExit")
                .accessibilityHint(onboarding.presentation == .welcome ? "Continue to the feature tour." : "Close Getting Started and explore the app.")
                .padding().frame(maxWidth: .infinity, alignment: .leading)
                .background(WorkshopTheme.cardBackground)
            }
        }
        .tint(WorkshopTheme.accent)
        .interactiveDismissDisabled(false)
        .onChange(of: scenePhase) { _, phase in
            // Welcome's task is canceled by its scene-phase identity. Tour stays user-paced.
            if phase != .active { headingFocused = false }
        }
    }
}

private struct OnboardingWelcomeView: View {
    let onboarding: OnboardingViewModel
    let reducedMotionFixture: Bool
    // Read system reduce motion from the environment supplied by the surrounding view hierarchy.
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    private var reduceMotion: Bool { systemReduceMotion || reducedMotionFixture }
    // Scene lifecycle value used to react when the interface becomes inactive or active.
    @Environment(\.scenePhase) private var scenePhase
    // Retain illuminated as local state for this view identity instead of recreating it in body.
    @State private var illuminated = false
    // Retain title visible as local state for this view identity instead of recreating it in body.
    @State private var titleVisible = false

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        // Arrange these child views vertically; the declared alignment and spacing control their shared
        // layout.
        VStack(alignment: .leading, spacing: 24) {
            ZStack {
                Image("WelcomeTower").resizable().scaledToFit()
                    .brightness(illuminated || reduceMotion ? 0 : -0.42)
                // Matches the power button in the registered app-icon artwork; purely decorative.
                GeometryReader { geometry in
                    Circle().fill(Color.red).frame(width: 8, height: 8)
                        .shadow(color: .red, radius: illuminated ? 12 : 0)
                        .position(x: geometry.size.width * 0.570, y: geometry.size.height * 0.228)
                        .opacity(illuminated || reduceMotion ? 0.9 : 0)
                }
            }
            .aspectRatio(1, contentMode: .fit)
            // Apply the declared size and alignment constraints at this point in the view’s modifier chain.
            .frame(maxWidth: 380).frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 28))
            .accessibilityHidden(true)
            // Display native text; its value comes from this composition or the model values passed into
            // it.
            Text("Red Computing").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                .opacity(titleVisible || reduceMotion ? 1 : 0)
            Text("Understand your parts.\nMake the build your own.").font(.title2)
            // Keep the activation closure separate from the label: constructing the view does not run the
            // action.
            Button("Explore Red Computing", action: onboarding.finishWelcome)
                // Apply the chosen control appearance while the enclosing button or link retains its
                // action.
                .buttonStyle(WorkshopButtonStyle(prominent: true))
        }
        // The task identity changes with scene phase or Reduce Motion mode, canceling
        // an obsolete delay. The static mode below never schedules automatic advancement.
        .task(id: reduceMotion ? nil : scenePhase) {
            // Motion preference changes cancel an in-flight automatic transition as well.
            guard scenePhase == .active else { return }
            if reduceMotion {
                illuminated = true
                titleVisible = true
                // Static equivalent; the user decides when to leave it.
                return
            }
            withAnimation(.easeInOut(duration: 1.1)) { illuminated = true }
            do {
                try await Task.sleep(for: .milliseconds(650))
                withAnimation(.easeIn(duration: 0.7)) { titleVisible = true }
                try await Task.sleep(for: .milliseconds(1750))
                try Task.checkCancellation()
                onboarding.finishWelcome()
            } catch { /* Skip, backgrounding and dismissal cancel this transition. */ }
        }
    }
}

struct GettingStartedView: View {
    let onboarding: OnboardingViewModel
    let revealBuilds: () -> Void

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        // Arrange these child views vertically; the declared alignment and spacing control their shared
        // layout.
        VStack(alignment: .leading, spacing: 14) {
            // Supply readable text and a symbol together; the surrounding label style controls their
            // presentation.
            Label("Getting Started", systemImage: "power").font(.title2.bold()).accessibilityAddTraits(.isHeader)
            // Display native text; its value comes from this composition or the model values passed into
            // it.
            Text("Explore the app or learn by making a real, named build. Replaying the tour leaves your components and saved builds unchanged.")
            if onboarding.guideActive {
                // Keep the activation closure separate from the label: constructing the view does not run
                // the action.
                Button("Return to Guided Build", action: revealBuilds).buttonStyle(WorkshopButtonStyle(prominent: true))
                Button("Exit guide", action: onboarding.exitGuide).buttonStyle(WorkshopButtonStyle())
            } else {
                Button("Replay Tour") { onboarding.showTour(includeWelcome: true) }.buttonStyle(WorkshopButtonStyle()).disabled(!onboarding.canPresent)
                if onboarding.canResume {
                    Button("Resume Guide") { onboarding.resumeGuide(); revealBuilds() }
                        // Apply the chosen control appearance while the enclosing button or link retains
                        // its action.
                        .buttonStyle(WorkshopButtonStyle(prominent: true)).disabled(!onboarding.canPresent)
                }
                Button("Start Guided Build") { onboarding.requestGuide(); revealBuilds() }
                    .buttonStyle(WorkshopButtonStyle()).disabled(!onboarding.canPresent)
            }
            if !onboarding.canPresent { Text("Finish the current operation or resolve workspace storage before starting guidance.").font(.subheadline) }
            if let error = onboarding.settingsError { Text(error).font(.subheadline) }
        }.workshopCard()
    }
}

struct BuildGuidanceCard: View {
    let onboarding: OnboardingViewModel
    let lesson: BuildLesson
    // Accessibility focus used to bring the current reading or lesson heading to attention.
    @AccessibilityFocusState private var headingFocused: Bool

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        // Arrange these child views vertically; the declared alignment and spacing control their shared
        // layout.
        VStack(alignment: .leading, spacing: 14) {
            // Display native text; its value comes from this composition or the model values passed into
            // it.
            Text("GUIDED BUILD").font(.caption.bold()).foregroundStyle(WorkshopTheme.secondaryText)
            Text(lesson.title).font(.title2.bold()).accessibilityAddTraits(.isHeader).accessibilityFocused($headingFocused)
            Text(lesson.explanation)
            if let error = onboarding.settingsError { Text(error).font(.subheadline) }
            if onboarding.workspace.activeBuild != nil {
                Text("You are editing a named build. Save updates its original snapshot. Save as New preserves the original and creates an independent copy.")
                if lesson == .save {
                    // Keep the activation closure separate from the label: constructing the view does not
                    // run the action.
                    Button("Name an Independent Copy", action: onboarding.workspace.saveAsNew)
                        // Apply the chosen control appearance while the enclosing button or link retains
                        // its action.
                        .buttonStyle(WorkshopButtonStyle(prominent: true)).disabled(!onboarding.workspace.canManageBuilds)
                }
            }
            if lesson == .save, onboarding.workspace.activeBuild == nil {
                Button("Name and Save Build", action: onboarding.workspace.save)
                    .buttonStyle(WorkshopButtonStyle(prominent: true)).disabled(!onboarding.workspace.canManageBuilds)
            }
            if lesson != .save {
                Button("Next Lesson", action: onboarding.advanceLesson).buttonStyle(WorkshopButtonStyle(prominent: true))
                    // Prevent activation when the supplied condition is true while keeping the control
                    // visible.
                    .disabled(!onboarding.canAdvanceLesson)
            }
            if lesson != onboarding.lessons.first {
                Button("Back") { onboarding.moveLesson(-1) }.buttonStyle(WorkshopButtonStyle())
            }
            Button("Skip step") { onboarding.moveLesson(1) }.buttonStyle(WorkshopButtonStyle())
            Button("Exit guide", action: onboarding.exitGuide).buttonStyle(WorkshopButtonStyle())
            Text("Exiting retains real edits under normal draft behavior. Completing this guide does not certify a complete or fully compatible PC.").font(.subheadline)
        }
        // Apply the shared card surface and spacing without moving presentation or domain logic into the
        // style.
        .workshopCard()
        // Expose a stable automation identifier; this is separate from the user-facing VoiceOver label.
        .accessibilityIdentifier("buildGuidanceCard")
        // Run the declared synchronization when this dependency changes; the layout continues to describe
        // current state.
        .onChange(of: lesson, initial: true) { headingFocused = true }
    }
}

struct GuidedBuildCompletionView: View {
    let saved: SavedBuild
    let viewBuild: () -> Void
    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        // Arrange these child views vertically; the declared alignment and spacing control their shared
        // layout.
        VStack(alignment: .leading, spacing: 16) {
            // Supply readable text and a symbol together; the surrounding label style controls their
            // presentation.
            Label("Your build is saved", systemImage: "checkmark.circle").font(.title2.bold()).accessibilityAddTraits(.isHeader)
            // Display native text; its value comes from this composition or the model values passed into
            // it.
            Text(saved.name).font(.headline)
            Text("This is an ordinary named snapshot in Saved Builds. Reopen it any time. Your next build uses the same editor and saving controls. Check unresolved compatibility and physical requirements before buying.")
            // Keep the activation closure separate from the label: constructing the view does not run the
            // action.
            Button("View My Build", action: viewBuild).buttonStyle(WorkshopButtonStyle(prominent: true))
        }.workshopCard().accessibilityIdentifier("guidedBuildCompletion")
    }
}
