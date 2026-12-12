// Presents saved snapshots and delegates save, open, copy, import, and sharing operations.
// Present named builds, their searchable summaries, and explicit management actions.
// Opening or replacing a build goes through unsaved-work protection in the shared model.

import SwiftUI

struct SavedBuildsView: View {
    // Create control bindings to the caller-owned observable model instead of a separate state copy.
    // Create bindings to properties of the existing observable reference without creating another model
    // instance.
    @Bindable var viewModel: MyBuildsViewModel
    let transfer: BuildTransferViewModel
    // Optional section target used to coordinate editor navigation and focus.
    let sectionFocus: AccessibilityFocusState<BuildSection?>.Binding
    // Retain search as local state for this view identity instead of recreating it in body.
    @State private var search = SavedBuildSearchViewModel()
    // Locale used by this presentation or matching operation; raw record identifiers are not localized.
    @Environment(\.locale) private var locale

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        // Create bindings to properties of the existing observable reference without creating another model
        // instance.
        @Bindable var search = search
        // Arrange these child views vertically; the declared alignment and spacing control their shared
        // layout.
        VStack(alignment: .leading, spacing: 16) {
            BuildSectionHeading(section: .savedBuilds, focus: sectionFocus)
            // Display native text; its value comes from this composition or the model values passed into
            // it.
            Text(viewModel.activeBuildName).font(.headline)
            BuildStorageStatusView(viewModel: viewModel)

            if let feedback = viewModel.operationFeedback, viewModel.errorMessage == nil {
                // Supply readable text and a symbol together; the surrounding label style controls their
                // presentation.
                Label(feedback.message, systemImage: "checkmark.circle")
                    .font(.subheadline)
                    .accessibilityElement(children: .combine)
                    // Expose a stable automation identifier; this is separate from the user-facing
                    // VoiceOver label.
                    .accessibilityIdentifier("buildOperationStatus")
            }

            VStack(alignment: .leading, spacing: 10) {
                // Keep the activation closure separate from the label: constructing the view does not run
                // the action.
                Button("Save", systemImage: "checkmark", action: viewModel.save)
                    // Apply the chosen control appearance while the enclosing button or link retains its
                    // action.
                    .buttonStyle(WorkshopButtonStyle(prominent: true))
                Button("Save as New", systemImage: "doc.on.doc", action: viewModel.saveAsNew)
                    .buttonStyle(WorkshopButtonStyle())
                Button("New Build", systemImage: "plus", action: viewModel.newBuild)
                    .buttonStyle(WorkshopButtonStyle())
            }
            // Prevent activation when the supplied condition is true while keeping the control visible.
            .disabled(!viewModel.canManageBuilds)

            VStack(alignment: .leading, spacing: 10) {
                Button("Share Current Configuration", systemImage: "square.and.arrow.up") {
                    transfer.showShare(viewModel.shareSnapshot(), workspace: viewModel)
                }
                .buttonStyle(WorkshopButtonStyle())
                .disabled(transfer.hasPresentation || viewModel.isCommitting || viewModel.availability == .loading)
                Button("Import Build", systemImage: "doc.badge.plus") { transfer.showingFileImporter = true }
                    .buttonStyle(WorkshopButtonStyle())
                    .disabled(transfer.hasPresentation || viewModel.isCommitting)
            }
            Divider()
            ScopedSearchField(title: "Search saved builds", placeholder: "Saved name or selected component",
                              identifier: "savedBuildSearchField", query: $search.query)
            Text("Results: \(search.results.count) of \(viewModel.savedBuilds.count) saved builds")
                .font(.subheadline).accessibilityIdentifier("savedBuildSearchCount")
            if viewModel.savedBuilds.isEmpty {
                Text(viewModel.storageAvailable
                     ? "No saved builds yet. Save a name for your current configuration—even if you haven’t chosen every part."
                     : "Saved builds are unavailable until loading succeeds.")
                    .font(.subheadline)
                    .foregroundStyle(WorkshopTheme.secondaryText)
            } else {
                if !viewModel.storageAvailable {
                    Text("Showing previously available saved builds. Resolve the storage issue above before opening or saving.")
                }
                if search.results.isEmpty {
                    Text("No saved builds match. Search saved names or selected component names and identifiers, or clear search.")
                }
                // Build repeated child views from these values; the supplied identity lets SwiftUI
                // associate each child with its data.
                ForEach(search.results) { result in
                    let build = result.build
                    Button {
                        viewModel.openBuild(build.id)
                    } label: {
                        // Arrange these controls or labels horizontally, using the declared spacing and
                        // alignment.
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(build.name).font(.headline)
                                if !search.query.isEmpty { Text(result.selectionSummary).font(.caption) }
                                Text(build.id == viewModel.activeBuildID ? "Active build · Tap to reopen saved version" : "Open saved build")
                                    .font(.caption)
                                    .foregroundStyle(WorkshopTheme.secondaryText)
                            }
                            Spacer()
                            if build.id == viewModel.activeBuildID {
                                Image(systemName: "checkmark.circle").accessibilityHidden(true)
                            }
                        }
                        // Apply the declared size and alignment constraints at this point in the view’s
                        // modifier chain.
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!viewModel.canManageBuilds)
                    // Supply an explicit human-readable name for assistive technologies.
                    .accessibilityLabel("Open saved build \(build.name)")
                    .accessibilityValue(search.query.isEmpty ? (build.id == viewModel.activeBuildID ? "Active build" : "Saved build") : result.selectionSummary)
                    .accessibilityHint(build.id == viewModel.activeBuildID ? "Reopens the saved version. You can choose what to do with unsaved changes." : "Opens this configuration for editing.")
                    .accessibilityAddTraits(build.id == viewModel.activeBuildID ? .isSelected : [])
                    Button("Share Saved Build") {
                        transfer.showShare(viewModel.shareSnapshot(savedID: build.id), workspace: viewModel)
                    }
                    .buttonStyle(WorkshopButtonStyle())
                    .accessibilityLabel("Share saved build \(build.name)")
                    .disabled(transfer.hasPresentation || viewModel.isCommitting)
                }
            }
        }
        // Apply the shared card surface and spacing without moving presentation or domain logic into the
        // style.
        .workshopCard()
        // Refresh searchable snapshots after saves/imports and catalog/locale changes.
        // Draft edits alone do not rebuild these records or change saved-search matches.
        .onChange(of: viewModel.savedBuilds, initial: true) {
            search.synchronize(builds: viewModel.savedBuilds, catalog: viewModel.catalogParts, locale: locale)
        }
        // Run the declared synchronization when this dependency changes; the layout continues to describe
        // current state.
        .onChange(of: viewModel.catalogParts) {
            search.synchronize(builds: viewModel.savedBuilds, catalog: viewModel.catalogParts, locale: locale)
        }
        .onChange(of: locale.identifier, initial: true) {
            search.synchronize(builds: viewModel.savedBuilds, catalog: viewModel.catalogParts, locale: locale)
        }
    }
}
