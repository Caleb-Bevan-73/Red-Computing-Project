import SwiftUI

struct ContentView: View {
    let viewModel: MyBuildsViewModel
    private let reducedMotionFixture: Bool
    @State private var onboarding: OnboardingViewModel
    @State private var transfer = BuildTransferViewModel()
    @State private var pendingOpen: UUID?
    @State private var selectedTab = WorkspaceTab.builds
    // Presentation only: returning to the editor retains its category search owners and build data.
    @State private var editorNavigation = BuildEditorNavigation()

    private enum WorkspaceTab: Hashable { case builds, compare, learn }

    init(viewModel: MyBuildsViewModel) {
        self.viewModel = viewModel
        reducedMotionFixture = OnboardingSettings.reducedMotionFixture
        _onboarding = State(initialValue: OnboardingViewModel(workspace: viewModel, settings: OnboardingSettings.live()))
    }

    var body: some View {
        @Bindable var onboarding = onboarding

        TabView(selection: $selectedTab) {
            NavigationStack {
                MyBuildsView(viewModel: viewModel, transfer: transfer, onboarding: onboarding, editorNavigation: $editorNavigation)
            }
            .tabItem { Label("My Builds", systemImage: "pc") }
            .tag(WorkspaceTab.builds)

            NavigationStack {
                ComparisonView()
            }
            .tabItem { Label("Compare", systemImage: "chart.bar.xaxis") }
            .tag(WorkspaceTab.compare)

            NavigationStack {
                KnowledgeView(onboarding: onboarding) {
                    editorNavigation.returnToEditor()
                    selectedTab = .builds
                }
            }
            .tabItem { Label("Learn", systemImage: "books.vertical") }
            .tag(WorkspaceTab.learn)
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
                editorNavigation.returnToEditor()
                selectedTab = .builds
            }
        }
        .onChange(of: onboarding.guideActive) { _, active in
            if active {
                editorNavigation.returnToEditor()
                selectedTab = .builds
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
            if let id = pendingOpen {
                pendingOpen = nil
                // Reveal the existing editor and its unsaved-change protection.
                selectedTab = .builds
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
