// Presents saved snapshots and delegates save, open, copy, import, and sharing operations.

import SwiftUI

struct SavedBuildsView: View {
    @Bindable var viewModel: MyBuildsViewModel
    let transfer: BuildTransferViewModel
    let sectionFocus: AccessibilityFocusState<BuildSection?>.Binding
    @State private var search = SavedBuildSearchViewModel()
    @Environment(\.locale) private var locale

    var body: some View {
        @Bindable var search = search
        VStack(alignment: .leading, spacing: 16) {
            BuildSectionHeading(section: .savedBuilds, focus: sectionFocus)
            Text(viewModel.activeBuildName).font(.headline)
            BuildStorageStatusView(viewModel: viewModel)

            if let feedback = viewModel.operationFeedback, viewModel.errorMessage == nil {
                Label(feedback.message, systemImage: "checkmark.circle")
                    .font(.subheadline)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("buildOperationStatus")
            }

            VStack(alignment: .leading, spacing: 10) {
                Button("Save", systemImage: "checkmark", action: viewModel.save)
                    .buttonStyle(WorkshopButtonStyle(prominent: true))
                Button("Save as New", systemImage: "doc.on.doc", action: viewModel.saveAsNew)
                    .buttonStyle(WorkshopButtonStyle())
                Button("New Build", systemImage: "plus", action: viewModel.newBuild)
                    .buttonStyle(WorkshopButtonStyle())
            }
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
                ForEach(search.results) { result in
                    let build = result.build
                    Button {
                        viewModel.openBuild(build.id)
                    } label: {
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
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!viewModel.canManageBuilds)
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
        .workshopCard()
        // Refresh searchable snapshots after saves/imports and catalog/locale changes.
        // Draft edits alone do not rebuild these records or change saved-search matches.
        .onChange(of: viewModel.savedBuilds, initial: true) {
            search.synchronize(builds: viewModel.savedBuilds, catalog: viewModel.catalogParts, locale: locale)
        }
        .onChange(of: viewModel.catalogParts) {
            search.synchronize(builds: viewModel.savedBuilds, catalog: viewModel.catalogParts, locale: locale)
        }
        .onChange(of: locale.identifier, initial: true) {
            search.synchronize(builds: viewModel.savedBuilds, catalog: viewModel.catalogParts, locale: locale)
        }
    }
}
