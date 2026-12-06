import Foundation

/// Value types crossing the storage actor boundary contain no UI state.
nonisolated struct WorkspaceCommit: Sendable {
    let workspace: BuildWorkspace
    let id: UUID
    var backupNeedsRepair = false
    var isNewInstallation = false
}

nonisolated struct RecoveryDraft: Identifiable, Codable, Equatable, Sendable {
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

    mutating func retain(_ workspace: BuildWorkspace, label: String) -> UUID {
        if let existing = drafts.first(where: { $0.workspace == workspace }) { return existing.id }
        let entry = RecoveryDraft(id: UUID(), label: label, workspace: workspace)
        drafts.append(entry)
        return entry.id
    }

    mutating func updateCurrent(_ workspace: BuildWorkspace) {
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
