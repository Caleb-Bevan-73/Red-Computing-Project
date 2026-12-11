// Presents fixed export snapshots and import previews before any saved-build change is committed.

import SwiftUI
import UIKit

struct BuildShareView: View {
    @Bindable var viewModel: BuildShareViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if viewModel.snapshot.hasSelections {
                        ShareOptionsView(viewModel: viewModel)
                        Text("Summary preview").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                        Text(viewModel.summary).textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("shareSummaryPreview")
                        if let detail = viewModel.snapshot.retainedDetails {
                            RetainedTransferDetailsView(details: detail)
                        }
                    } else {
                        ContentUnavailableView("Choose a component first", systemImage: "cpu",
                            description: Text("There is nothing to share yet. Partial builds with at least one component can be shared."))
                    }
                }
                .padding(24)
                .frame(maxWidth: 850, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .navigationTitle("Share Build")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

private struct ShareOptionsView: View {
    @Bindable var viewModel: BuildShareViewModel
    @FocusState private var titleFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Share title").font(.headline)
            TextField("Share title", text: $viewModel.title, axis: .vertical)
                .font(.body).frame(minHeight: 44)
                .contentShape(Rectangle())
                .onTapGesture { titleFocused = true }
                .focused($titleFocused)
                .submitLabel(.done)
                .onSubmit { titleFocused = false }
                .accessibilityLabel("Share title")
                .accessibilityIdentifier("shareTitle")
            if !viewModel.validTitle {
                Text("Enter a nonblank title of at most 512 characters, without control characters.")
            }
            Text("This title changes the export only. Your local build is unchanged.")
                .font(.subheadline).foregroundStyle(WorkshopTheme.secondaryText)
            Toggle("Include product source links in summary", isOn: $viewModel.includeLinks)
            ShareLink("Share Summary", item: viewModel.summary)
                .buttonStyle(WorkshopButtonStyle())
                .disabled(!viewModel.validTitle)
            Button("Copy Summary") {
                UIPasteboard.general.string = viewModel.summary
                viewModel.copyFeedback = String(localized: "Summary copied.")
            }
            .buttonStyle(WorkshopButtonStyle())
            .disabled(!viewModel.validTitle)
            // Share an editable file only after preparation produced an immutable staged
            // attachment. Text summary sharing remains a separate representation of the snapshot.
            if let attachment = viewModel.attachment {
                ShareLink("Share Editable Build", item: attachment, preview: SharePreview(viewModel.title))
                    .buttonStyle(WorkshopButtonStyle())
                    .accessibilityIdentifier("shareEditableBuild")
            } else {
                Button(viewModel.preparationError == nil ? "Prepare Editable Build" : "Retry Preparing Editable Build") {
                    Task { await viewModel.prepareFile() }
                }
                .buttonStyle(WorkshopButtonStyle())
                .disabled(viewModel.isPreparing || !viewModel.validTitle)
            }
            if viewModel.isPreparing { ProgressView("Preparing build file") }
            if let error = viewModel.preparationError { Text(error).accessibilityIdentifier("sharePreparationError") }
            if let copied = viewModel.copyFeedback { Text(copied).accessibilityIdentifier("summaryCopied") }
        }
        .workshopCard()
        .task { await viewModel.prepareFile() }
    }
}

struct BuildImportView: View {
    @Bindable var viewModel: BuildImportViewModel
    let workspace: MyBuildsViewModel
    let requestOpen: (UUID) -> Void
    @FocusState private var nameFocused: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Import an independent copy").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                    Text("Your open draft stays unchanged. Compatibility is recalculated using this device’s catalog. Sender names and optional metadata are unverified.")
                    if let imported = viewModel.importedID {
                        Label("Added to Saved Builds", systemImage: "checkmark.circle")
                            .accessibilityIdentifier("importSucceeded")
                        // Import has already committed an independent snapshot. Ask the parent to
                        // open it after dismissal, where ordinary unsaved-draft protection can run.
                        Button("Open Imported Build") { requestOpen(imported); dismiss() }
                            .buttonStyle(WorkshopButtonStyle())
                    } else {
                        Text("Build name").font(.headline)
                        TextField("Build name", text: $viewModel.name, axis: .vertical)
                            .font(.body).frame(minHeight: 44)
                            .contentShape(Rectangle())
                            .onTapGesture { nameFocused = true }
                            .focused($nameFocused)
                            .submitLabel(.done)
                            .onSubmit { nameFocused = false }
                            .accessibilityLabel("Build name")
                            .accessibilityIdentifier("importBuildName")
                            .disabled(viewModel.isImporting)
                        if !viewModel.validName {
                            Text("Enter a nonblank name of at most 512 characters, without control characters.")
                        }
                        Button("Add as New Build") { Task { await viewModel.confirm(using: workspace) } }
                            .buttonStyle(WorkshopButtonStyle(prominent: true))
                            .disabled(!viewModel.canSubmit || !workspace.canManageBuilds)
                            .accessibilityIdentifier("confirmBuildImport")
                        if !workspace.canManageBuilds {
                            Text("Finish loading or resolving the workspace before adding this build. You can keep reviewing or cancel.")
                        }
                    }
                    if viewModel.isImporting { ProgressView("Adding saved build") }
                    if let error = viewModel.errorMessage { Text(error).accessibilityIdentifier("importError") }
                    Text(viewModel.preview.summary(title: viewModel.name, includeLinks: false))
                        .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("importSummaryPreview")
                    Text("Sender app version: \(viewModel.document.sourceVersion) · Sender export time: \(viewModel.document.exportedAt)")
                        .font(.caption).foregroundStyle(WorkshopTheme.secondaryText)
                    if let details = viewModel.preview.retainedDetails {
                        RetainedTransferDetailsView(details: details)
                    }
                }
                .padding(24)
                .frame(maxWidth: 850, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .navigationTitle("Import Build")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(viewModel.importedID == nil ? "Cancel" : "Done") { dismiss() }
                        .disabled(viewModel.isImporting)
                }
            }
        }
        .interactiveDismissDisabled(viewModel.isImporting)
    }
}

struct RetainedTransferDetailsView: View {
    let details: String

    var body: some View {
        DisclosureGroup("Retained transfer information (unverified, read-only)") {
            Text(details).font(.caption).textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            Text("Optional fields are retained for re-export. They do not establish product specifications or compatibility.")
                .font(.caption)
        }
    }
}
