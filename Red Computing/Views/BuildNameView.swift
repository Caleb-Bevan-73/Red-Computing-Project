// Collects a build name and presents save progress using the workspace view model.
// Present naming controls, validation feedback, focus, and explicit save/cancel actions.
// The view model decides whether a submitted name may be committed.

import SwiftUI

struct BuildNameView: View {
    // Create control bindings to the caller-owned observable model instead of a separate state copy.
    // Create bindings to properties of the existing observable reference without creating another model
    // instance.
    @Bindable var viewModel: MyBuildsViewModel
    // Whether the naming field should own keyboard focus.
    @FocusState private var nameFocused: Bool
    // Accessibility focus used to expose validation feedback to assistive technologies.
    @AccessibilityFocusState(for: .voiceOver) private var errorFocused: Bool

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        // Use the existing navigation container to own this task’s push history and native Back behavior.
        NavigationStack {
            // Let content scroll through the available viewport instead of assuming it fits on one screen.
            ScrollView {
                // Arrange these child views vertically; the declared alignment and spacing control their
                // shared layout.
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 12) {
                        // Display native text; its value comes from this composition or the model values
                        // passed into it.
                        Text("Build name").font(.headline)
                            .accessibilityAddTraits(.isHeader)
                        // Bind editable text to its source of truth so typing updates the owning
                        // presentation state.
                        TextField("Build name", text: $viewModel.buildName,
                                  prompt: Text("For example, Gaming PC").foregroundStyle(WorkshopTheme.secondaryText), axis: .vertical)
                            .font(.body)
                            .lineLimit(1...2)
                            // Apply the declared size and alignment constraints at this point in the view’s
                            // modifier chain.
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                            .onTapGesture { nameFocused = true }
                            // Connect keyboard focus to local focus state so the screen can request or
                            // dismiss editing.
                            .focused($nameFocused)
                            // Expose a stable automation identifier; this is separate from the user-facing
                            // VoiceOver label.
                            .accessibilityIdentifier("buildNameField")
                            // Supply an explicit human-readable name for assistive technologies.
                            .accessibilityLabel("Build name")
                            .textInputAutocapitalization(.words)
                            .submitLabel(.done)
                            .onSubmit { viewModel.submitName() }
                            // Prevent activation when the supplied condition is true while keeping the
                            // control visible.
                            .disabled(viewModel.isCommitting)
                        Text("You can save a build before selecting all its components.")
                            .font(.subheadline)
                            .foregroundStyle(.primary)
                    }
                    // Apply the shared card surface and spacing without moving presentation or domain logic
                    // into the style.
                    .workshopCard()
                    if let message = viewModel.errorMessage {
                        // Supply readable text and a symbol together; the surrounding label style controls
                        // their presentation.
                        Label(message, systemImage: "exclamationmark.triangle")
                            .accessibilityElement(children: .combine)
                            // Bind assistive-technology focus to presentation state rather than changing
                            // the underlying data.
                            .accessibilityFocused($errorFocused)
                    }
                }
                // Inset this view at this point in the modifier chain; modifier order affects the resulting
                // layout.
                .padding(24)
                .frame(maxWidth: 650)
                .frame(maxWidth: .infinity)
            }
            // Run the declared synchronization when this dependency changes; the layout continues to
            // describe current state.
            .onChange(of: viewModel.errorMessage) { _, message in
                if message != nil { errorFocused = true }
            }
            // Set the title exposed by the surrounding navigation container.
            .navigationTitle("Save Build")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                // Try a single action row first, then stack the same actions when text or
                // window width needs more room. Neither layout shrinks the labels to make them fit.
                ViewThatFits(in: .horizontal) {
                    // Arrange these controls or labels horizontally, using the declared spacing and
                    // alignment.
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
        // Keep the activation closure separate from the label: constructing the view does not run the
        // action.
        Button("Cancel", action: viewModel.cancelNaming)
            // Apply the chosen control appearance while the enclosing button or link retains its action.
            .buttonStyle(WorkshopButtonStyle())
            // Expose a stable automation identifier; this is separate from the user-facing VoiceOver label.
            .accessibilityIdentifier("cancelBuildName")
            // Prevent activation when the supplied condition is true while keeping the control visible.
            .disabled(viewModel.isCommitting)
        Button("Save", action: viewModel.submitName)
            .buttonStyle(WorkshopButtonStyle(prominent: true))
            .disabled(!viewModel.canSubmitName)
            .accessibilityIdentifier("submitBuildName")
    }
}
