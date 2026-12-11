// Composes the build editor, saved builds, and guidance around the authoritative workspace view model.

import SwiftUI
import Accessibility

struct MyBuildsView: View {
    @Bindable var viewModel: MyBuildsViewModel
    @Bindable var transfer: BuildTransferViewModel
    var onboarding: OnboardingViewModel? = nil
    @Binding var editorNavigation: BuildEditorNavigation
    let openCompare: () -> Void
    @AccessibilityFocusState private var sectionFocus: BuildSection?
    @State private var announcedFeedbackID: UUID?
    @State private var namingSheetVisible = false

    private func destinationBinding(for route: BuildEditorDestination) -> Binding<Bool> {
        // Project the parent's binding through its typed destination subscript.
        // Every picker/guide route therefore uses the same mutual-exclusion rule.
        $editorNavigation[dynamicMember: \.[presenting: route]]
    }

    var body: some View {
        // Separate the reading viewport from translucent navigation and tab bars.
        ScrollViewReader { proxy in
            VStack(spacing: 0) {
                BuildSectionJumpMenu { section in
                    // An immediate jump avoids motion and focuses the real heading.
                    sectionFocus = nil
                    proxy.scrollTo(section, anchor: .top)
                    sectionFocus = section
                }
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
                            Text("Choose one component in each category. Incomplete builds can be saved.")
                                .font(.subheadline).foregroundStyle(WorkshopTheme.secondaryText)
                            ForEach(viewModel.componentKinds) { kind in
                                PartPickerView(kind: kind, viewModel: viewModel, isBrowsing: destinationBinding(for: .component(kind))) { onboarding?.didInspect($0) }
                                Divider()
                            }
                            Text("\(viewModel.selectedComponentCount) of \(viewModel.componentKinds.count) components selected")
                                .font(.caption).foregroundStyle(WorkshopTheme.secondaryText)
                        }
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
                        Button(action: openCompare) {
                            Label("Open Compare Tab", systemImage: "chart.bar.xaxis")
                                .font(.headline).frame(maxWidth: .infinity).padding()
                        }
                        .buttonStyle(WorkshopButtonStyle())
                        .accessibilityIdentifier("openCompareTab")
                        .accessibilityHint("Switches to Compare. Use the My Builds tab to return to your work.")
                    }
                    .padding(24)
                    .frame(maxWidth: 850)
                    .frame(maxWidth: .infinity)
                }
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
        .navigationTitle("My Builds")
        .fileImporter(isPresented: $transfer.showingFileImporter, allowedContentTypes: [.redBuild]) { result in
            switch result {
            case .success(let url): transfer.receive(url, workspace: viewModel)
            case .failure(let error): transfer.notice = error.localizedDescription
            }
        }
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
        .sheet(isPresented: $viewModel.showingNamePrompt, onDismiss: {
            viewModel.cancelNaming()
            namingSheetVisible = false
            announceCompletion()
        }) {
            BuildNameView(viewModel: viewModel)
                .onAppear { namingSheetVisible = true }
        }
    }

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
