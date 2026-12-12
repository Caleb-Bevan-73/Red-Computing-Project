// Presents storage health and explicit recovery actions from the workspace view model.
// Present storage warnings, recovery choices, and their available actions.
// Recovery and replacement operations are requested from the view model, never performed by layout code.

import SwiftUI

struct BuildStorageStatusView: View {
    // Create control bindings to the caller-owned observable model instead of a separate state copy.
    // Create bindings to properties of the existing observable reference without creating another model
    // instance.
    @Bindable var viewModel: MyBuildsViewModel

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        // Arrange these child views vertically; the declared alignment and spacing control their shared
        // layout.
        VStack(alignment: .leading, spacing: 12) {
            // Display native text; its value comes from this composition or the model values passed into
            // it.
            Text(viewModel.statusText)
                .font(.subheadline)
                .foregroundStyle(WorkshopTheme.secondaryText)
                // Expose a stable automation identifier; this is separate from the user-facing VoiceOver
                // label.
                .accessibilityIdentifier("draftPersistenceStatus")
            if viewModel.availability == .loading || viewModel.isCommitting {
                // Show an explicit in-progress state while the associated work is not yet ready to read.
                ProgressView("Working with local storage")
            }
            if let message = viewModel.errorMessage {
                // Supply readable text and a symbol together; the surrounding label style controls their
                // presentation.
                Label(message, systemImage: "exclamationmark.triangle")
                    .font(.subheadline)
                    .accessibilityIdentifier("buildStorageError")
            }
            if viewModel.availability == .blocked {
                // Keep the activation closure separate from the label: constructing the view does not run
                // the action.
                Button("Retry Loading Saved Builds", action: viewModel.retryLoad)
                    // Apply the chosen control appearance while the enclosing button or link retains its
                    // action.
                    .buttonStyle(WorkshopButtonStyle())
                    // Prevent activation when the supplied condition is true while keeping the control
                    // visible.
                    .disabled(viewModel.isCommitting)
            }
            if viewModel.backupAvailable {
                Button("Restore Last Good Backup") { viewModel.showingBackupConfirmation = true }
                    .buttonStyle(WorkshopButtonStyle())
                    .disabled(viewModel.isCommitting)
            }
            if viewModel.draftError != nil {
                Button(viewModel.storageAvailable ? "Retry Keeping Draft" : "Protect Current Work",
                       action: viewModel.retryDraftSave)
                    .buttonStyle(WorkshopButtonStyle())
                    .disabled(!viewModel.canEdit)
            }
            // Backup health is independent of the primary save result. Retry maintenance
            // without implying that the user's successfully committed workspace was lost.
            if viewModel.backupWarning != nil {
                Button("Retry Backup", action: viewModel.retryBackup)
                    .buttonStyle(WorkshopButtonStyle())
                    .disabled(!viewModel.canManageBuilds)
            }
            if viewModel.recoveryError != nil && viewModel.recovery == nil {
                Button("Retry Reading Recovery Work", action: viewModel.retryRecoveryProtection)
                    .buttonStyle(WorkshopButtonStyle())
                    .disabled(viewModel.isCommitting)
            }
            if let recovery = viewModel.recovery {
                Text(recovery.needsChoice
                     ? "Choose which workspace to resume. Each alternative is kept separately; component selections are never merged."
                     : "Other recovery workspaces remain available until you explicitly discard them.")
                    .font(.subheadline)
                Button("Review Recovery Workspaces") { viewModel.showingRecovery = true }
                    .buttonStyle(WorkshopButtonStyle())
                    .accessibilityIdentifier("reviewRecovery")
                    .disabled(viewModel.isCommitting)
            }
        }
        // Present the available choices explicitly before their corresponding action closures are run.
        .confirmationDialog("Restore the last good backup?", isPresented: $viewModel.showingBackupConfirmation, titleVisibility: .visible) {
            Button("Restore Backup", action: viewModel.restoreBackup)
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("The backup may precede your latest edits. Existing primary file bytes will be preserved separately. Any open recovery work remains available.")
        }
        // Connect modal presentation to the supplied state; dismissing it follows the declared binding and
        // callbacks.
        .sheet(isPresented: $viewModel.showingRecovery) {
            WorkspaceRecoveryView(viewModel: viewModel)
        }
    }
}

private struct WorkspaceRecoveryView: View {
    // Presentation model supplying this view with prepared state and user-action methods.
    let viewModel: MyBuildsViewModel
    // System presentation action supplied by the surrounding view hierarchy.
    @Environment(\.dismiss) private var dismiss
    // Retain confirming discard as local state for this view identity instead of recreating it in body.
    @State private var confirmingDiscard = false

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
                    Text("Resuming a workspace replaces the editor and saved-build list with that version. The other workspaces remain here.")
                        .font(.body)
                    if viewModel.availability == .blocked {
                        Text("The primary workspace must be loaded or explicitly restored from backup before a recovery workspace can replace it. Your recovery work remains protected separately.")
                            .font(.subheadline)
                    }
                    // Each row represents an entire alternative workspace, including saved builds.
                    // Resuming is a whole-workspace choice, not a merge of selected component fields.
                    ForEach(viewModel.recovery?.drafts ?? []) { draft in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(draft.label).font(.headline).accessibilityAddTraits(.isHeader)
                            Text("Named builds: \(draft.workspace.savedBuilds.count) · Draft components: \(PartKind.allCases.filter { !draft.workspace.configuration[$0].isEmpty }.count)")
                                .font(.subheadline)
                            if let active = draft.workspace.savedBuilds.first(where: { $0.id == draft.workspace.activeBuildID }) {
                                Text("Active: \(active.name)")
                            }
                            // IDs make unfamiliar selections inspectable without inventing names.
                            ForEach(PartKind.allCases) { kind in
                                if !draft.workspace.configuration[kind].isEmpty {
                                    Text("\(kind.title): \(draft.workspace.configuration[kind])")
                                        .font(.caption)
                                        .textSelection(.enabled)
                                }
                            }
                            // Keep the activation closure separate from the label: constructing the view
                            // does not run the action.
                            Button("Resume \(draft.label)") { viewModel.resumeRecovery(draft.id) }
                                // Apply the chosen control appearance while the enclosing button or link
                                // retains its action.
                                .buttonStyle(WorkshopButtonStyle())
                                // Prevent activation when the supplied condition is true while keeping the
                                // control visible.
                                .disabled(!viewModel.canResumeRecovery)
                        }
                        // Apply the shared card surface and spacing without moving presentation or domain
                        // logic into the style.
                        .workshopCard()
                    }
                    if let error = viewModel.recoveryError {
                        Text(error)
                        Button("Retry Recovery Protection", action: viewModel.retryRecoveryProtection)
                            .buttonStyle(WorkshopButtonStyle())
                            .disabled(viewModel.isCommitting)
                    }
                    if viewModel.storageAvailable {
                        Button("Discard Other Recovery Workspaces", role: .destructive) { confirmingDiscard = true }
                            .buttonStyle(WorkshopButtonStyle())
                            .disabled(viewModel.isCommitting || viewModel.draftPersistence != .kept)
                    }
                }
                // Inset this view at this point in the modifier chain; modifier order affects the resulting
                // layout.
                .padding(24)
                // Apply the declared size and alignment constraints at this point in the view’s modifier
                // chain.
                .frame(maxWidth: 850)
                .frame(maxWidth: .infinity)
            }
            // Set the title exposed by the surrounding navigation container.
            .navigationTitle("Recovery Workspaces")
            // Place the following actions in the system toolbar or keyboard toolbar using their declared
            // placements.
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.disabled(viewModel.isCommitting)
                }
            }
            // Present the available choices explicitly before their corresponding action closures are run.
            .confirmationDialog("Discard the other recovery workspaces?", isPresented: $confirmingDiscard, titleVisibility: .visible) {
                Button("Discard Other Recovery Workspaces", role: .destructive,
                       action: viewModel.discardOtherRecoveryWorkspaces)
                Button("Cancel", role: .cancel) { }
            } message: {
                Text("Your current workspace will be committed first. Separate recovery alternatives will then be removed. This cannot be undone.")
            }
        }
        .interactiveDismissDisabled(viewModel.isCommitting)
    }
}
