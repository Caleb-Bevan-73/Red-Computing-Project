// Distinguishes primary commits, backup health, and recoverable drafts in the storage state.
// Describe commit identities, recovery drafts, and the editor's storage availability.
// Persistence status is explicit so the UI can distinguish unsaved work from committed data.

import Foundation

/// Value types crossing the storage actor boundary contain no UI state.
nonisolated struct WorkspaceCommit: Sendable {
    let workspace: BuildWorkspace
    // Identifies this value within its owning collection or stored snapshot.
    let id: UUID
    var backupNeedsRepair = false
    // Explicit first-install signal; an empty workspace alone does not imply a first launch.
    var isNewInstallation = false
}

nonisolated struct RecoveryDraft: Identifiable, Codable, Equatable, Sendable {
    // Identifies this value within its owning collection or stored snapshot.
    let id: UUID
    var label: String
    var workspace: BuildWorkspace
}

/// Only unresolved alternatives are retained, not a chronological edit history.
nonisolated struct WorkspaceRecovery: Codable, Equatable, Sendable {
    var version = 2
    var drafts: [RecoveryDraft] = []
    var activeID: UUID?
    var needsChoice = true

    // Keep a recovery alternative with its identity so distinct workspaces are not silently merged
    // together.
    mutating func retain(_ workspace: BuildWorkspace, label: String) -> UUID {
        // Keep one alternative per complete workspace value. Repeated protection
        // of identical work should reuse its recovery identity rather than multiply choices.
        if let existing = drafts.first(where: { $0.workspace == workspace }) { return existing.id }
        let entry = RecoveryDraft(id: UUID(), label: label, workspace: workspace)
        drafts.append(entry)
        return entry.id
    }

    // Update the currently protected recovery draft while retaining the other available alternatives.
    mutating func updateCurrent(_ workspace: BuildWorkspace) {
        // Only the active recovery draft follows ongoing edits. Other alternatives
        // remain separate until the user explicitly resumes or discards them.
        if let index = drafts.firstIndex(where: { $0.id == activeID }) {
            drafts[index].workspace = workspace
        } else {
            activeID = retain(workspace, label: "Work kept during recovery")
        }
    }
}

enum WorkspaceAvailability: Equatable {
    case loading
    case ready
    case blocked
    case choosingRecovery
}

enum DraftPersistenceState: Equatable {
    case unchanged
    case saving
    case kept
    case failed
    case recoveryKept
    case memoryOnly
}
