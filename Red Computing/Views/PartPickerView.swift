// Connects a component category to candidate browsing and workspace-validated selection.

import SwiftUI

struct PartPickerView: View {
    let kind: PartKind
    let viewModel: MyBuildsViewModel
    let onBrowse: (PartKind) -> Void
    @State private var search: ComponentSearchViewModel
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

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(kind.title).font(.headline)
                .accessibilityAddTraits(.isHeader)
            if let unavailable = viewModel.unavailableSelection(for: kind) {
                Label("Unavailable selection: \(unavailable). Replace or remove it explicitly.", systemImage: "exclamationmark.triangle")
                    .font(.subheadline)
                Button("Remove unavailable \(kind.title)") { viewModel.select("", for: kind) }
                    .buttonStyle(WorkshopButtonStyle())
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
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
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
        .navigationDestination(isPresented: $isBrowsing) {
            PartSelectionView(search: search).onAppear { onBrowse(kind) }
        }
    }
}
