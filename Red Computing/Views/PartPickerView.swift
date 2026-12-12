// Connects a component category to candidate browsing and workspace-validated selection.
// Show quick product choices and a route to the complete category browser.
// Both routes use the same build selection state and prepared compatibility rules.

import SwiftUI

struct PartPickerView: View {
    // Typed category that selects the applicable component or presentation path.
    let kind: PartKind
    // Presentation model supplying this view with prepared state and user-action methods.
    let viewModel: MyBuildsViewModel
    let onBrowse: (PartKind) -> Void
    // Retain search as local state for this view identity instead of recreating it in body.
    @State private var search: ComponentSearchViewModel
    // Two-way access to the caller-owned is browsing value; edits flow back through this binding.
    @Binding private var isBrowsing: Bool

    init(kind: PartKind, viewModel: MyBuildsViewModel, isBrowsing: Binding<Bool>, onBrowse: @escaping (PartKind) -> Void = { _ in }) {
        self.onBrowse = onBrowse
        _isBrowsing = isBrowsing
        self.kind = kind
        self.viewModel = viewModel
        // Keep each category's query through browser closure without preparing
        // documents or compatibility until that category browser is opened.
        _search = State(initialValue: ComponentSearchViewModel(kind: kind, workspace: viewModel, prepareImmediately: false))
    }

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        // Arrange these child views vertically; the declared alignment and spacing control their shared
        // layout.
        VStack(alignment: .leading, spacing: 8) {
            // Display native text; its value comes from this composition or the model values passed into
            // it.
            Text(kind.title).font(.headline)
                .accessibilityAddTraits(.isHeader)
            if let unavailable = viewModel.unavailableSelection(for: kind) {
                // Supply readable text and a symbol together; the surrounding label style controls their
                // presentation.
                Label("Unavailable selection: \(unavailable). Replace or remove it explicitly.", systemImage: "exclamationmark.triangle")
                    .font(.subheadline)
                // Keep the activation closure separate from the label: constructing the view does not run
                // the action.
                Button("Remove unavailable \(kind.title)") { viewModel.select("", for: kind) }
                    // Apply the chosen control appearance while the enclosing button or link retains its
                    // action.
                    .buttonStyle(WorkshopButtonStyle())
                    // Prevent activation when the supplied condition is true while keeping the control
                    // visible.
                    .disabled(!viewModel.canEdit)
            }
            Menu {
                Button("None / Remove selection") {
                    viewModel.select("", for: kind)
                }
                // The quick menu uses the same workspace compatibility result as the detailed
                // browser. Its disabled state is guidance; select() also validates the action.
                ForEach(viewModel.quickOptions(for: kind)) { option in
                    Button {
                        viewModel.select(option.id, for: kind)
                    } label: {
                        Label("\(option.part.name) — \(option.status.rawValue)",
                              systemImage: viewModel.configuration[kind] == option.id ? "checkmark.circle" : "circle")
                    }
                    .disabled(!option.canSelect)
                    .accessibilityAddTraits(viewModel.configuration[kind] == option.id ? .isSelected : [])
                }
            } label: {
                Label(viewModel.selectionLabel(for: kind),
                      systemImage: "chevron.up.chevron.down")
                    .multilineTextAlignment(.leading)
                    // Preserve the full vertical text measurement while still allowing horizontal wrapping.
                    .fixedSize(horizontal: false, vertical: true)
                    // Apply the declared size and alignment constraints at this point in the view’s
                    // modifier chain.
                    .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            // Supply an explicit human-readable name for assistive technologies.
            .accessibilityLabel(viewModel.selectionLabel(for: kind))
            .disabled(!viewModel.canEdit)
            .accessibilityValue("\(kind.title), \(viewModel.option(for: viewModel.configuration[kind], kind: kind)?.status.rawValue ?? (viewModel.unavailableSelection(for: kind) == nil ? "No selection" : "Unavailable selection"))")
            if viewModel.optionCount(for: kind) > 12 {
                Text("Quick choices above. Browse and search all \(viewModel.optionCount(for: kind)) options below.")
                    .font(.caption).foregroundStyle(WorkshopTheme.secondaryText)
            }
            Button {
                isBrowsing = true
            } label: {
                Text("Browse \(kind.rawValue) options and compatibility")
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
        }
        // Describe how a destination is rendered within the current navigation hierarchy.
        .navigationDestination(isPresented: $isBrowsing) {
            PartSelectionView(search: search).onAppear { onBrowse(kind) }
        }
    }
}
