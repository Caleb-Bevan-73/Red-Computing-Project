// Presents fixed export snapshots and import previews before any saved-build change is committed.
// Compose sharing controls, import previews, and retained-detail explanations.
// System sharing is requested explicitly; merely viewing an incoming build does not save it.

import SwiftUI
import UIKit

struct BuildShareView: View {
    // Create control bindings to the caller-owned observable model instead of a separate state copy.
    // Create bindings to properties of the existing observable reference without creating another model
    // instance.
    @Bindable var viewModel: BuildShareViewModel
    // System presentation action supplied by the surrounding view hierarchy.
    @Environment(\.dismiss) private var dismiss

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
                    if viewModel.snapshot.hasSelections {
                        ShareOptionsView(viewModel: viewModel)
                        // Display native text; its value comes from this composition or the model values
                        // passed into it.
                        Text("Summary preview").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                        Text(viewModel.summary).textSelection(.enabled)
                            // Preserve the full vertical text measurement while still allowing horizontal
                            // wrapping.
                            .fixedSize(horizontal: false, vertical: true)
                            // Expose a stable automation identifier; this is separate from the user-facing
                            // VoiceOver label.
                            .accessibilityIdentifier("shareSummaryPreview")
                        if let detail = viewModel.snapshot.retainedDetails {
                            RetainedTransferDetailsView(details: detail)
                        }
                    } else {
                        // Explain the unavailable or empty state explicitly instead of leaving a silently
                        // blank content area.
                        ContentUnavailableView("Choose a component first", systemImage: "cpu",
                            description: Text("There is nothing to share yet. Partial builds with at least one component can be shared."))
                    }
                }
                // Inset this view at this point in the modifier chain; modifier order affects the resulting
                // layout.
                .padding(24)
                // Apply the declared size and alignment constraints at this point in the view’s modifier
                // chain.
                .frame(maxWidth: 850, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            // Set the title exposed by the surrounding navigation container.
            .navigationTitle("Share Build")
            // Place the following actions in the system toolbar or keyboard toolbar using their declared
            // placements.
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

private struct ShareOptionsView: View {
    // Create control bindings to the caller-owned observable model instead of a separate state copy.
    // Create bindings to properties of the existing observable reference without creating another model
    // instance.
    @Bindable var viewModel: BuildShareViewModel
    @FocusState private var titleFocused: Bool

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        // Arrange these child views vertically; the declared alignment and spacing control their shared
        // layout.
        VStack(alignment: .leading, spacing: 16) {
            // Display native text; its value comes from this composition or the model values passed into
            // it.
            Text("Share title").font(.headline)
            // Bind editable text to its source of truth so typing updates the owning presentation state.
            TextField("Share title", text: $viewModel.title, axis: .vertical)
                .font(.body).frame(minHeight: 44)
                .contentShape(Rectangle())
                .onTapGesture { titleFocused = true }
                // Connect keyboard focus to local focus state so the screen can request or dismiss editing.
                .focused($titleFocused)
                .submitLabel(.done)
                .onSubmit { titleFocused = false }
                // Supply an explicit human-readable name for assistive technologies.
                .accessibilityLabel("Share title")
                // Expose a stable automation identifier; this is separate from the user-facing VoiceOver
                // label.
                .accessibilityIdentifier("shareTitle")
            if !viewModel.validTitle {
                Text("Enter a nonblank title of at most 512 characters, without control characters.")
            }
            Text("This title changes the export only. Your local build is unchanged.")
                .font(.subheadline).foregroundStyle(WorkshopTheme.secondaryText)
            Toggle("Include product source links in summary", isOn: $viewModel.includeLinks)
            // Offer the prepared value to the system share interface only after the user requests sharing.
            ShareLink("Share Summary", item: viewModel.summary)
                // Apply the chosen control appearance while the enclosing button or link retains its
                // action.
                .buttonStyle(WorkshopButtonStyle())
                // Prevent activation when the supplied condition is true while keeping the control visible.
                .disabled(!viewModel.validTitle)
            // Keep the activation closure separate from the label: constructing the view does not run the
            // action.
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
        // Apply the shared card surface and spacing without moving presentation or domain logic into the
        // style.
        .workshopCard()
        // Attach work to this view’s lifecycle; cancellation of asynchronous work remains cooperative.
        .task { await viewModel.prepareFile() }
    }
}

struct BuildImportView: View {
    // Create control bindings to the caller-owned observable model instead of a separate state copy.
    // Create bindings to properties of the existing observable reference without creating another model
    // instance.
    @Bindable var viewModel: BuildImportViewModel
    let workspace: MyBuildsViewModel
    let requestOpen: (UUID) -> Void
    // Whether the naming field should own keyboard focus.
    @FocusState private var nameFocused: Bool
    // System presentation action supplied by the surrounding view hierarchy.
    @Environment(\.dismiss) private var dismiss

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
                    // Display native text; its value comes from this composition or the model values passed
                    // into it.
                    Text("Import an independent copy").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                    Text("Your open draft stays unchanged. Compatibility is recalculated using this device’s catalog. Sender names and optional metadata are unverified.")
                    if let imported = viewModel.importedID {
                        // Supply readable text and a symbol together; the surrounding label style controls
                        // their presentation.
                        Label("Added to Saved Builds", systemImage: "checkmark.circle")
                            // Expose a stable automation identifier; this is separate from the user-facing
                            // VoiceOver label.
                            .accessibilityIdentifier("importSucceeded")
                        // Import has already committed an independent snapshot. Ask the parent to
                        // open it after dismissal, where ordinary unsaved-draft protection can run.
                        Button("Open Imported Build") { requestOpen(imported); dismiss() }
                            // Apply the chosen control appearance while the enclosing button or link
                            // retains its action.
                            .buttonStyle(WorkshopButtonStyle())
                    } else {
                        Text("Build name").font(.headline)
                        // Bind editable text to its source of truth so typing updates the owning
                        // presentation state.
                        TextField("Build name", text: $viewModel.name, axis: .vertical)
                            .font(.body).frame(minHeight: 44)
                            .contentShape(Rectangle())
                            .onTapGesture { nameFocused = true }
                            // Connect keyboard focus to local focus state so the screen can request or
                            // dismiss editing.
                            .focused($nameFocused)
                            .submitLabel(.done)
                            .onSubmit { nameFocused = false }
                            // Supply an explicit human-readable name for assistive technologies.
                            .accessibilityLabel("Build name")
                            .accessibilityIdentifier("importBuildName")
                            // Prevent activation when the supplied condition is true while keeping the
                            // control visible.
                            .disabled(viewModel.isImporting)
                        if !viewModel.validName {
                            Text("Enter a nonblank name of at most 512 characters, without control characters.")
                        }
                        // Keep the activation closure separate from the label: constructing the view does
                        // not run the action.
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
                // Inset this view at this point in the modifier chain; modifier order affects the resulting
                // layout.
                .padding(24)
                // Apply the declared size and alignment constraints at this point in the view’s modifier
                // chain.
                .frame(maxWidth: 850, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            // Set the title exposed by the surrounding navigation container.
            .navigationTitle("Import Build")
            // Place the following actions in the system toolbar or keyboard toolbar using their declared
            // placements.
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

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        DisclosureGroup("Retained transfer information (unverified, read-only)") {
            // Display native text; its value comes from this composition or the model values passed into
            // it.
            Text(details).font(.caption).textSelection(.enabled)
                // Preserve the full vertical text measurement while still allowing horizontal wrapping.
                .fixedSize(horizontal: false, vertical: true)
            Text("Optional fields are retained for re-export. They do not establish product specifications or compatibility.")
                .font(.caption)
        }
    }
}
