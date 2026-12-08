// Provides a labeled search field with consistent clearing and accessibility behavior.

import SwiftUI

/// Mirrors Learn's expanding accessible input; query state belongs to its screen model.
struct ScopedSearchField: View {
    let title: LocalizedStringKey
    let placeholder: LocalizedStringKey
    let identifier: String
    @Binding var query: String
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            TextField(title, text: $query,
                      prompt: Text(placeholder).foregroundStyle(WorkshopTheme.secondaryText), axis: .vertical)
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .onTapGesture { focused = true }
                .accessibilityIdentifier(identifier)
                .accessibilityLabel(Text(title))
                .accessibilityAddTraits(.isSearchField)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($focused)
                .onSubmit { focused = false }
            if !query.isEmpty {
                Button("Clear Search") { query = "" }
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
