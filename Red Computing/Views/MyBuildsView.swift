// Composes the build editor, saved builds, and guidance around the authoritative workspace view model.
// Compose the editor sections and connect controls to the shared workspace view model.
// Focus, announcements, sheet visibility, and scrolling are transient interface concerns kept separate from
// saved builds.

import SwiftUI
import Accessibility

struct MyBuildsView: View {
    // Create control bindings to the caller-owned observable model instead of a separate state copy.
    // Create bindings to properties of the existing observable reference without creating another model
    // instance.
    @Bindable var viewModel: MyBuildsViewModel
    @Bindable var transfer: BuildTransferViewModel
    var onboarding: OnboardingViewModel? = nil
    // Two-way access to the caller-owned editor navigation value; edits flow back through this binding.
    @Binding var editorNavigation: BuildEditorNavigation
    let openCompare: () -> Void
    // Optional section target used to coordinate editor navigation and focus.
    @AccessibilityFocusState private var sectionFocus: BuildSection?
    // Last feedback event already announced to accessibility, avoiding duplicate speech.
    @State private var announcedFeedbackID: UUID?
    // Local sheet state used to coordinate presentation with the naming view model.
    @State private var namingSheetVisible = false

    // Expose a destination-specific Boolean binding backed by the existing editor path.
    private func destinationBinding(for route: BuildEditorDestination) -> Binding<Bool> {
        // Project the parent's binding through its typed destination subscript.
        // Every picker/guide route therefore uses the same mutual-exclusion rule.
        $editorNavigation[dynamicMember: \.[presenting: route]]
    }

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        // Separate the reading viewport from translucent navigation and tab bars.
        ScrollViewReader { proxy in
            // Arrange these child views vertically; the declared alignment and spacing control their shared
            // layout.
            VStack(spacing: 0) {
                BuildSectionJumpMenu { section in
                    // An immediate jump avoids motion and focuses the real heading.
                    sectionFocus = nil
                    proxy.scrollTo(section, anchor: .top)
                    sectionFocus = section
                }
                // Let content scroll through the available viewport instead of assuming it fits on one
                // screen.
                ScrollView {
                    VStack(alignment: .leading, spacing: 26) {
                        PageIntroView(eyebrow: "RED COMPUTING / WORKSHOP", title: "Your next build\nstarts here.",
                                  subtitle: "Choose your parts. Understand your options. Build with confidence.", icon: "square.stack.3d.up")
                        if let onboarding {
                            if let saved = onboarding.completedBuild {
                                GuidedBuildCompletionView(saved: saved) {
                                    onboarding.dismissCompletion()
                                    viewModel.openBuild(saved.id)
                                }.id("guideCompletion")
                            }
                            if let lesson = onboarding.lesson, lesson == .save, viewModel.storageAvailable,
                               !viewModel.showingRecovery, !viewModel.showingBackupConfirmation {
                                BuildGuidanceCard(onboarding: onboarding, lesson: lesson).id("guidance")
                            }
                        }
                        if let notice = viewModel.catalogNotice {
                            // Supply readable text and a symbol together; the surrounding label style
                            // controls their presentation.
                            Label(notice, systemImage: "exclamationmark.triangle")
                                .font(.subheadline).workshopCard()
                        }
                        SavedBuildsView(viewModel: viewModel, transfer: transfer, sectionFocus: $sectionFocus)
                        if let details = viewModel.retainedTransferDetails {
                            RetainedTransferDetailsView(details: details).workshopCard()
                        }

                        if let onboarding, let lesson = onboarding.lesson,
                           lesson == .select || lesson == .inspect, viewModel.storageAvailable {
                            BuildGuidanceCard(onboarding: onboarding, lesson: lesson).id("guidance")
                        }
                        VStack(alignment: .leading, spacing: 18) {
                            BuildSectionHeading(section: .components, focus: $sectionFocus)
                            // Display native text; its value comes from this composition or the model
                            // values passed into it.
                            Text("Choose one component in each category. Incomplete builds can be saved.")
                                .font(.subheadline).foregroundStyle(WorkshopTheme.secondaryText)
                            // Build repeated child views from these values; the supplied identity lets
                            // SwiftUI associate each child with its data.
                            ForEach(viewModel.componentKinds) { kind in
                                PartPickerView(kind: kind, viewModel: viewModel, isBrowsing: destinationBinding(for: .component(kind))) { onboarding?.didInspect($0) }
                                Divider()
                            }
                            Text("\(viewModel.selectedComponentCount) of \(viewModel.componentKinds.count) components selected")
                                .font(.caption).foregroundStyle(WorkshopTheme.secondaryText)
                        }
                        // Apply the shared card surface and spacing without moving presentation or domain
                        // logic into the style.
                        .workshopCard()

                        if let onboarding, onboarding.lesson == .understand, viewModel.storageAvailable {
                            BuildGuidanceCard(onboarding: onboarding, lesson: .understand).id("guidance")
                        }
                        BuildCompatibilityView(checks: viewModel.compatibilityChecks, sectionFocus: $sectionFocus)

                        VStack(alignment: .leading, spacing: 14) {
                            BuildSectionHeading(section: .resources, focus: $sectionFocus)
                            if viewModel.selectedParts.isEmpty {
                                Label("Select components to see their specifications and learning resources.", systemImage: "link")
                                    .foregroundStyle(WorkshopTheme.secondaryText)
                                    .workshopCard()
                            }
                            ForEach(viewModel.selectedParts) { part in
                                PartResourceView(part: part)
                            }
                            ArticleLinkView(article: .compatibility, presentation: destinationBinding(for: .compatibilityGuide))
                            ArticleLinkView(article: .checklist, presentation: destinationBinding(for: .purchaseChecklist))
                        }
                        // Keep the activation closure separate from the label: constructing the view does
                        // not run the action.
                        Button(action: openCompare) {
                            Label("Open Compare Tab", systemImage: "chart.bar.xaxis")
                                .font(.headline).frame(maxWidth: .infinity).padding()
                        }
                        // Apply the chosen control appearance while the enclosing button or link retains
                        // its action.
                        .buttonStyle(WorkshopButtonStyle())
                        // Expose a stable automation identifier; this is separate from the user-facing
                        // VoiceOver label.
                        .accessibilityIdentifier("openCompareTab")
                        .accessibilityHint("Switches to Compare. Use the My Builds tab to return to your work.")
                    }
                    // Inset this view at this point in the modifier chain; modifier order affects the
                    // resulting layout.
                    .padding(24)
                    // Apply the declared size and alignment constraints at this point in the view’s
                    // modifier chain.
                    .frame(maxWidth: 850)
                    .frame(maxWidth: .infinity)
                }
                // Run the declared synchronization when this dependency changes; the layout continues to
                // describe current state.
                .onChange(of: onboarding?.lesson) { _, lesson in
                    if lesson != nil { proxy.scrollTo("guidance", anchor: .top) }
                }
                .onChange(of: onboarding?.completedBuild?.id) { _, id in
                    if id != nil { proxy.scrollTo("guideCompletion", anchor: .top) }
                }
            }
        }
        // Keep spacing inside the scrollable content rather than shrinking its
        // viewport into a hard strip above the tab bar and below section controls.
        .contentMargins(.vertical, 16, for: .scrollContent)
        .scrollEdgeEffectStyle(.soft, for: .top)
        // Keep actions legible as they approach the floating bottom tab bar.
        .scrollEdgeEffectHidden(true, for: .bottom)
        // Set the title exposed by the surrounding navigation container.
        .navigationTitle("My Builds")
        // Ask the system to select an allowed document; reading and validation remain in the transfer
        // workflow.
        .fileImporter(isPresented: $transfer.showingFileImporter, allowedContentTypes: [.redBuild]) { result in
            switch result {
            case .success(let url): transfer.receive(url, workspace: viewModel)
            case .failure(let error): transfer.notice = error.localizedDescription
            }
        }
        // Present the available choices explicitly before their corresponding action closures are run.
        .confirmationDialog("Save your changes before continuing?",
                            isPresented: $viewModel.showingUnsavedChanges,
                            titleVisibility: .visible) {
            Button("Save and Continue", action: viewModel.saveAndContinue)
            Button("Discard Changes", role: .destructive, action: viewModel.discardAndContinue)
            Button("Cancel", role: .cancel, action: viewModel.cancelSwitch)
        } message: {
            Text("Your saved builds will stay unchanged unless you save.")
        }
        .onChange(of: viewModel.showingUnsavedChanges) { _, visible in
            if !visible { viewModel.switchDialogDidDismiss() }
        }
        .onChange(of: viewModel.errorMessage) { _, message in
            // The sheet owns focus for its own error; do not speak it twice.
            if let message, !viewModel.showingNamePrompt {
                AccessibilityNotification.Announcement(message).post()
            }
        }
        .onChange(of: viewModel.operationFeedback?.id) { _, _ in
            announceCompletion()
        }
        // Connect modal presentation to the supplied state; dismissing it follows the declared binding and
        // callbacks.
        .sheet(isPresented: $viewModel.showingNamePrompt, onDismiss: {
            viewModel.cancelNaming()
            namingSheetVisible = false
            announceCompletion()
        }) {
            BuildNameView(viewModel: viewModel)
                // Synchronize when this view appears; appearance can happen more than once during
                // navigation.
                .onAppear { namingSheetVisible = true }
        }
    }

    // Announce each identified completion once and move focus only when the existing presentation permits
    // it.
    private func announceCompletion() {
        // A successful save can arrive before its sheet finishes dismissing. Wait
        // until the editor owns focus, and use the feedback ID to announce completion only once.
        guard !namingSheetVisible, !viewModel.showingNamePrompt, !viewModel.showingUnsavedChanges,
              let feedback = viewModel.operationFeedback, feedback.id != announcedFeedbackID else { return }
        announcedFeedbackID = feedback.id
        var announcement = AttributedString(feedback.message)
        announcement.accessibilitySpeechAnnouncementPriority = .low
        AccessibilityNotification.Announcement(announcement).post()
    }
}
