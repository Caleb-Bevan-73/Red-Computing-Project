// Collects a build name and presents save progress using the workspace view model.

import SwiftUI

struct BuildNameView: View {
    @Bindable var viewModel: MyBuildsViewModel
    @FocusState private var nameFocused: Bool
    @AccessibilityFocusState(for: .voiceOver) private var errorFocused: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Build name").font(.headline)
                            .accessibilityAddTraits(.isHeader)
                        TextField("Build name", text: $viewModel.buildName,
                                  prompt: Text("For example, Gaming PC").foregroundStyle(WorkshopTheme.secondaryText), axis: .vertical)
                            .font(.body)
                            .lineLimit(1...2)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                            .onTapGesture { nameFocused = true }
                            .focused($nameFocused)
                            .accessibilityIdentifier("buildNameField")
                            .accessibilityLabel("Build name")
                            .textInputAutocapitalization(.words)
                            .submitLabel(.done)
                            .onSubmit { viewModel.submitName() }
                            .disabled(viewModel.isCommitting)
                        Text("You can save a build before selecting all its components.")
                            .font(.subheadline)
                            .foregroundStyle(.primary)
                    }
                    .workshopCard()
                    if let message = viewModel.errorMessage {
                        Label(message, systemImage: "exclamationmark.triangle")
                            .accessibilityElement(children: .combine)
                            .accessibilityFocused($errorFocused)
                    }
                }
                .padding(24)
                .frame(maxWidth: 650)
                .frame(maxWidth: .infinity)
            }
            .onChange(of: viewModel.errorMessage) { _, message in
                if message != nil { errorFocused = true }
            }
            .navigationTitle("Save Build")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                // Try a single action row first, then stack the same actions when text or
                // window width needs more room. Neither layout shrinks the labels to make them fit.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 16) { namingActions }
                    VStack(alignment: .leading, spacing: 12) { namingActions }
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(WorkshopTheme.cardBackground)
            }
        }
        // Keep this naming task present while its transaction is pending. A failed
        // save can then show its error and retain the entered name for an explicit retry.
        .interactiveDismissDisabled(viewModel.isCommitting)
    }

    @ViewBuilder
    private var namingActions: some View {
        Button("Cancel", action: viewModel.cancelNaming)
            .buttonStyle(WorkshopButtonStyle())
            .accessibilityIdentifier("cancelBuildName")
            .disabled(viewModel.isCommitting)
        Button("Save", action: viewModel.submitName)
            .buttonStyle(WorkshopButtonStyle(prominent: true))
            .disabled(!viewModel.canSubmitName)
            .accessibilityIdentifier("submitBuildName")
    }
}
