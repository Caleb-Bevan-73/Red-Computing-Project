// Presents storage health and explicit recovery actions from the workspace view model.

import SwiftUI

struct BuildStorageStatusView: View {
    @Bindable var viewModel: MyBuildsViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(viewModel.statusText)
                .font(.subheadline)
                .foregroundStyle(WorkshopTheme.secondaryText)
                .accessibilityIdentifier("draftPersistenceStatus")
            if viewModel.availability == .loading || viewModel.isCommitting {
                ProgressView("Working with local storage")
            }
            if let message = viewModel.errorMessage {
                Label(message, systemImage: "exclamationmark.triangle")
                    .font(.subheadline)
                    .accessibilityIdentifier("buildStorageError")
            }
            if viewModel.availability == .blocked {
                Button("Retry Loading Saved Builds", action: viewModel.retryLoad)
                    .buttonStyle(WorkshopButtonStyle())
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
        .confirmationDialog("Restore the last good backup?", isPresented: $viewModel.showingBackupConfirmation, titleVisibility: .visible) {
            Button("Restore Backup", action: viewModel.restoreBackup)
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("The backup may precede your latest edits. Existing primary file bytes will be preserved separately. Any open recovery work remains available.")
        }
        .sheet(isPresented: $viewModel.showingRecovery) {
            WorkspaceRecoveryView(viewModel: viewModel)
        }
    }
}

private struct WorkspaceRecoveryView: View {
    let viewModel: MyBuildsViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var confirmingDiscard = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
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
                            Button("Resume \(draft.label)") { viewModel.resumeRecovery(draft.id) }
                                .buttonStyle(WorkshopButtonStyle())
                                .disabled(!viewModel.canResumeRecovery)
                        }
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
                .padding(24)
                .frame(maxWidth: 850)
                .frame(maxWidth: .infinity)
            }
            .navigationTitle("Recovery Workspaces")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.disabled(viewModel.isCommitting)
                }
            }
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
