// Composes the main tabs and coordinates shared presentation and incoming build-file requests.
// Compose the shared tabs and coordinate root navigation, onboarding, and incoming files.
// Long-lived feature models are retained here and passed into child views instead of recreated per body
// evaluation.

import SwiftUI

struct ContentView: View {
    // Presentation model supplying this view with prepared state and user-action methods.
    let viewModel: MyBuildsViewModel
    private let reducedMotionFixture: Bool
    // Retain onboarding as local state for this view identity instead of recreating it in body.
    @State private var onboarding: OnboardingViewModel
    // Retain transfer as local state for this view identity instead of recreating it in body.
    @State private var transfer = BuildTransferViewModel()
    // Incoming file request waiting until the current presentation can handle it.
    @State private var pendingOpen: UUID?
    // Retain navigation as local state for this view identity instead of recreating it in body.
    @State private var navigation = WorkspaceNavigationViewModel()
    // Retain comparison state at the tab container's lifetime. Recreating its
    // view model inside a tab's body would lose user choices when views are reconstructed.
    @State private var comparison = ComparisonViewModel()

    // Whether an active task presentation currently prevents competing onboarding.
    private var focusedTaskActive: Bool {
        viewModel.showingNamePrompt || viewModel.showingUnsavedChanges ||
        viewModel.showingRecovery || viewModel.showingBackupConfirmation || viewModel.isCommitting ||
        transfer.hasPresentation || transfer.showingFileImporter || onboarding.isPresented
    }

    init(viewModel: MyBuildsViewModel) {
        self.viewModel = viewModel
        reducedMotionFixture = OnboardingSettings.reducedMotionFixture
        // Initialize retained onboarding state from this same workspace owner rather than constructing a
        // second build editor.
        _onboarding = State(initialValue: OnboardingViewModel(workspace: viewModel, settings: OnboardingSettings.live()))
    }

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        // Create bindings to properties of the existing observable reference without creating another model
        // instance.
        @Bindable var onboarding = onboarding
        @Bindable var navigation = navigation

        // Share one selected-tab binding while each task retains its existing navigation history.
        TabView(selection: $navigation.selectedTab) {
            Tab("My Builds", systemImage: "pc", value: WorkspaceTab.builds) {
                // Use the existing navigation container to own this task’s push history and native Back
                // behavior.
                NavigationStack {
                    MyBuildsView(viewModel: viewModel, transfer: transfer, onboarding: onboarding,
                                 editorNavigation: $navigation.editor, openCompare: {
                        navigation.openCompare(presentationActive: focusedTaskActive)
                    })
                }
            }
            Tab("Compare", systemImage: "chart.bar.xaxis", value: WorkspaceTab.compare) {
                // Keep Compare’s guide chain in the shared path so the cross-tab reveal action can return
                // to its surface.
                NavigationStack(path: $navigation.comparisonPath) {
                    ComparisonView(viewModel: comparison, surfaceRequest: navigation.comparisonSurfaceRequest)
                        // Describe how a destination is rendered within the current navigation hierarchy.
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
        // Connect modal presentation to the supplied state; dismissing it follows the declared binding and
        // callbacks.
        .sheet(isPresented: $onboarding.isPresented, onDismiss: onboarding.presentationDidDismiss) {
            OnboardingPresentationView(onboarding: onboarding, reducedMotionFixture: reducedMotionFixture)
        }
        // Attach work to this view’s lifecycle; cancellation of asynchronous work remains cooperative.
        .task {
            await viewModel.waitForIdle()
            if !transfer.hasPresentation { onboarding.evaluateEligibility() }
        }
        // Run the declared synchronization when this dependency changes; the layout continues to describe
        // current state.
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
        // Handle a URL delivered to the app without making the view itself decode or commit the document.
        .onOpenURL { transfer.receive($0, workspace: viewModel) }
        .sheet(item: $transfer.share, onDismiss: { transfer.didDismiss() }) { preview in
            BuildShareView(viewModel: preview)
        }
        .sheet(item: $transfer.incoming, onDismiss: {
            transfer.didDismiss()
            // Opening the imported build waits until its preview sheet has disappeared.
            // The ordinary open action can then present unsaved-change protection without competing sheets.
            // Defer opening the newly imported build until the import sheet has dismissed, avoiding
            // competing presentations.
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
                // Arrange these child views vertically; the declared alignment and spacing control their
                // shared layout.
                VStack(alignment: .leading, spacing: 8) {
                    // Display native text; its value comes from this composition or the model values passed
                    // into it.
                    Text(notice).font(.subheadline)
                    if let url = transfer.retryURL {
                        // Keep the activation closure separate from the label: constructing the view does
                        // not run the action.
                        Button("Retry Reading Build File") { transfer.receive(url, workspace: viewModel) }
                            // Apply the chosen control appearance while the enclosing button or link
                            // retains its action.
                            .buttonStyle(WorkshopButtonStyle())
                            // Prevent activation when the supplied condition is true while keeping the
                            // control visible.
                            .disabled(transfer.isReading)
                    }
                    Button("Dismiss Message") { transfer.notice = nil; transfer.retryURL = nil }
                        .buttonStyle(WorkshopButtonStyle())
                }
                // Inset this view at this point in the modifier chain; modifier order affects the resulting
                // layout.
                .padding()
                .background(WorkshopTheme.cardBackground)
            } else if transfer.isReading {
                // Show an explicit in-progress state while the associated work is not yet ready to read.
                ProgressView("Reading build file").padding()
            }
        }
    }
}

#Preview {
    ContentView(viewModel: MyBuildsViewModel())
}
