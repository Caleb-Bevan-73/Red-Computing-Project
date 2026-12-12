// Provides a labeled search field with consistent clearing and accessibility behavior.
// Provide a consistently labeled search field with clear and keyboard-dismiss actions.
// The binding edits caller-owned text while focus remains local interface state.

import SwiftUI

/// Mirrors Learn's expanding accessible input; query state belongs to its screen model.
struct ScopedSearchField: View {
    // Text used as the visible title or control label for this value.
    let title: LocalizedStringKey
    let placeholder: LocalizedStringKey
    let identifier: String
    // User-entered search text, kept separate from the prepared records and active filter criteria.
    @Binding var query: String
    @FocusState private var focused: Bool

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        // Arrange these child views vertically; the declared alignment and spacing control their shared
        // layout.
        VStack(alignment: .leading, spacing: 8) {
            // Display native text; its value comes from this composition or the model values passed into
            // it.
            Text(title).font(.headline)
            // Bind editable text to its source of truth so typing updates the owning presentation state.
            TextField(title, text: $query,
                      prompt: Text(placeholder).foregroundStyle(WorkshopTheme.secondaryText), axis: .vertical)
                .font(.body)
                // Preserve the full vertical text measurement while still allowing horizontal wrapping.
                .fixedSize(horizontal: false, vertical: true)
                // Apply the declared size and alignment constraints at this point in the view’s modifier
                // chain.
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .onTapGesture { focused = true }
                // Expose a stable automation identifier; this is separate from the user-facing VoiceOver
                // label.
                .accessibilityIdentifier(identifier)
                // Supply an explicit human-readable name for assistive technologies.
                .accessibilityLabel(Text(title))
                .accessibilityAddTraits(.isSearchField)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                // Connect keyboard focus to local focus state so the screen can request or dismiss editing.
                .focused($focused)
                .onSubmit { focused = false }
            if !query.isEmpty {
                // Keep the activation closure separate from the label: constructing the view does not run
                // the action.
                Button("Clear Search") { query = "" }
                    // Apply the chosen control appearance while the enclosing button or link retains its
                    // action.
                    .buttonStyle(WorkshopButtonStyle())
                    .accessibilityIdentifier(identifier + "Clear")
            }
            // Ending editing changes focus only. Keep Clear Search separate so keyboard
            // dismissal never silently deletes the query or resets the screen's filter state.
            if focused {
                Button("Done") { focused = false }
                    .font(.body)
                    .buttonStyle(WorkshopButtonStyle())
                    .accessibilityLabel("Done Editing Search")
                    .accessibilityIdentifier(identifier + "KeyboardDone")
            }
        }
    }
}
