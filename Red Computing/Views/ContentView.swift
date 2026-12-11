// Composes the main tabs and coordinates shared presentation and incoming build-file requests.

import SwiftUI

struct ContentView: View {
    let viewModel: MyBuildsViewModel
    private let reducedMotionFixture: Bool
    @State private var onboarding: OnboardingViewModel
    @State private var transfer = BuildTransferViewModel()
    @State private var pendingOpen: UUID?
    @State private var navigation = WorkspaceNavigationViewModel()
    // Retain comparison state at the tab container's lifetime. Recreating its
    // view model inside a tab's body would lose user choices when views are reconstructed.
    @State private var comparison = ComparisonViewModel()

    private var focusedTaskActive: Bool {
        viewModel.showingNamePrompt || viewModel.showingUnsavedChanges ||
        viewModel.showingRecovery || viewModel.showingBackupConfirmation || viewModel.isCommitting ||
        transfer.hasPresentation || transfer.showingFileImporter || onboarding.isPresented
    }

    init(viewModel: MyBuildsViewModel) {
        self.viewModel = viewModel
        reducedMotionFixture = OnboardingSettings.reducedMotionFixture
        _onboarding = State(initialValue: OnboardingViewModel(workspace: viewModel, settings: OnboardingSettings.live()))
    }

    var body: some View {
        @Bindable var onboarding = onboarding
        @Bindable var navigation = navigation

        TabView(selection: $navigation.selectedTab) {
            Tab("My Builds", systemImage: "pc", value: WorkspaceTab.builds) {
                NavigationStack {
                    MyBuildsView(viewModel: viewModel, transfer: transfer, onboarding: onboarding,
                                 editorNavigation: $navigation.editor, openCompare: {
                        navigation.openCompare(presentationActive: focusedTaskActive)
                    })
                }
            }
            Tab("Compare", systemImage: "chart.bar.xaxis", value: WorkspaceTab.compare) {
                NavigationStack(path: $navigation.comparisonPath) {
                    ComparisonView(viewModel: comparison, surfaceRequest: navigation.comparisonSurfaceRequest)
                        .navigationDestination(for: GuideDestination.self) { destination in
                            GuideDestinationView(destination: destination)
                        }
                }
                .environment(\.tracksGuideNavigation, true)
                .environment(\.guideNavigation, navigation)
            }
            Tab("Learn", systemImage: "books.vertical", value: WorkspaceTab.learn) {
                NavigationStack {
                    KnowledgeView(onboarding: onboarding, revealBuilds: navigation.revealEditor)
                }
            }
        }
        .sheet(isPresented: $onboarding.isPresented, onDismiss: onboarding.presentationDidDismiss) {
            OnboardingPresentationView(onboarding: onboarding, reducedMotionFixture: reducedMotionFixture)
        }
        .task {
            await viewModel.waitForIdle()
            if !transfer.hasPresentation { onboarding.evaluateEligibility() }
        }
        .onChange(of: viewModel.buildOperation?.id) { onboarding.consumeBuildOperation() }
        .onChange(of: onboarding.presentation) { _, presentation in
            // Protected New Build presents its normal dialog from the editor after this sheet closes.
            if presentation == .chooseDraft {
                navigation.revealEditor()
            }
        }
        .onChange(of: onboarding.guideActive) { _, active in
            if active {
                navigation.revealEditor()
            }
        }
        .onChange(of: transfer.hasPresentation || transfer.showingFileImporter, initial: true) { _, visible in
            onboarding.setExternalPresentationActive(visible)
            if !visible { onboarding.evaluateEligibility() }
        }
        .tint(WorkshopTheme.accent)
        .onOpenURL { transfer.receive($0, workspace: viewModel) }
        .sheet(item: $transfer.share, onDismiss: { transfer.didDismiss() }) { preview in
            BuildShareView(viewModel: preview)
        }
        .sheet(item: $transfer.incoming, onDismiss: {
            transfer.didDismiss()
            // Opening the imported build waits until its preview sheet has disappeared.
            // The ordinary open action can then present unsaved-change protection without competing sheets.
            if let id = pendingOpen {
                pendingOpen = nil
                // Reveal the existing editor and its unsaved-change protection.
                navigation.revealEditor()
                viewModel.openBuild(id)
            }
        }) { preview in
            BuildImportView(viewModel: preview, workspace: viewModel) { pendingOpen = $0 }
        }
        .safeAreaInset(edge: .top) {
            if let notice = transfer.notice {
                VStack(alignment: .leading, spacing: 8) {
                    Text(notice).font(.subheadline)
                    if let url = transfer.retryURL {
                        Button("Retry Reading Build File") { transfer.receive(url, workspace: viewModel) }
                            .buttonStyle(WorkshopButtonStyle())
                            .disabled(transfer.isReading)
                    }
                    Button("Dismiss Message") { transfer.notice = nil; transfer.retryURL = nil }
                        .buttonStyle(WorkshopButtonStyle())
                }
                .padding()
                .background(WorkshopTheme.cardBackground)
            } else if transfer.isReading {
                ProgressView("Reading build file").padding()
            }
        }
    }
}

#Preview {
    ContentView(viewModel: MyBuildsViewModel())
}
