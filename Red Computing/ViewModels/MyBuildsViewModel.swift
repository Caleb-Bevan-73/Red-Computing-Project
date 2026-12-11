// Owns workspace editing and coordinates ordered saves, explicit build switches, and recovery choices.

import Foundation
import Observation

@MainActor
@Observable
final class MyBuildsViewModel {
    private let store: any BuildStoring
    private let catalog: [Part]
    let catalogNotice: String?
    @ObservationIgnored private let catalogIndex: BuildCompatibility.CatalogIndex
    @ObservationIgnored private let partsByKind: [PartKind: [Part]]
    @ObservationIgnored private let quickParts: [PartKind: [Part]]
    @ObservationIgnored private var optionConfiguration: BuildConfiguration?
    @ObservationIgnored private var optionCache: [PartKind: [PartOption]] = [:]
    private var workspace = BuildWorkspace()
    // The disk commit ID detects outside writes; revisions track newer edits still in memory.
    private var commitID: UUID?
    private var revision: UInt64 = 0
    private var persistedRevision: UInt64?
    @ObservationIgnored private var tail: Task<Void, Never>?
    private var hasScratchWork = false
    private var recoveryReadable = true

    /// Reports build-action outcomes, including cancellation and failure.
    /// Successful save/open outcomes are published after the workspace transaction commits.
    struct BuildOperation: Identifiable, Equatable {
        enum Outcome: Equatable { case saved(SavedBuild), openedNew, opened(UUID), canceled, failed }
        let id = UUID()
        let outcome: Outcome
    }
    private(set) var buildOperation: BuildOperation?
    private(set) var isNewInstallation = false

    private(set) var availability: WorkspaceAvailability = .loading
    private(set) var draftPersistence: DraftPersistenceState = .unchanged
    private(set) var isCommitting = false
    private(set) var backupAvailable = false
    private(set) var recovery: WorkspaceRecovery?
    private(set) var loadError: String?
    private(set) var draftError: String?
    private(set) var commitError: String?
    private(set) var recoveryError: String?
    private(set) var backupWarning: String?
    private(set) var validationMessage: String?
    private(set) var operationFeedback: OperationFeedback?

    struct OperationFeedback: Identifiable {
        let id = UUID()
        let message: String
    }

    var errorMessage: String? {
        let messages = [loadError, draftError, commitError, recoveryError, backupWarning, validationMessage].compactMap { $0 }
        return messages.isEmpty ? nil : messages.joined(separator: " ")
    }
    var storageAvailable: Bool { availability == .ready }
    // Blocked primary storage can still allow scratch edits; persistDraft attempts
    // separate recovery protection and reports whether those edits actually reached disk.
    var canEdit: Bool { availability != .loading && availability != .choosingRecovery && !isCommitting }
    var canManageBuilds: Bool { storageAvailable && !isCommitting }
    var canResumeRecovery: Bool {
        !isCommitting && commitID != nil && (availability == .ready || availability == .choosingRecovery)
    }
    var showingRecovery = false
    var showingBackupConfirmation = false
    var showingUnsavedChanges = false
    var showingNamePrompt = false {
        didSet {
            if oldValue && !showingNamePrompt && !isCommitting {
                buildOperation = BuildOperation(outcome: .canceled)
                namingAction = nil
                pendingSwitch = nil
            }
        }
    }
    var buildName = ""
    private var pendingSwitch: SwitchAction?
    private var namingAction: NamingAction?

    private enum SwitchAction { case newBuild, open(UUID) }
    private enum NamingAction { case save, copy, saveAndContinue }

    convenience init() {
        self.init(store: BuildStore.live(), catalog: ComponentCatalog.parts, catalogNotice: ComponentCatalog.loadNotice)
    }

    init(store: any BuildStoring, catalog: [Part], catalogNotice: String? = nil) {
        self.store = store
        self.catalog = catalog
        self.catalogNotice = catalogNotice
        catalogIndex = BuildCompatibility.CatalogIndex(catalog)
        let groups = Dictionary(grouping: catalog, by: \.kind)
        partsByKind = groups
        quickParts = groups.mapValues { parts in
            parts.count <= 12 ? parts : Array(parts.filter(\.isQuickChoice).prefix(8))
        }
        enqueue { await self.load(initial: true) }
    }

    /// Used by isolated tests and lifecycle callers to await work already submitted.
    func waitForIdle() async {
        let pending = tail
        await pending?.value
    }

    /// Submission order is explicit, including across actor suspension points.
    /// A task is never canceled to "undo" a write that may already have committed.
    private func enqueue(_ operation: @escaping @MainActor () async -> Void) {
        // Main-actor tasks can interleave whenever they await. Chaining each task
        // to the previous one keeps disk operations in the order the user requested.
        let previous = tail
        tail = Task { @MainActor in
            await previous?.value
            await operation()
        }
    }

    var savedBuilds: [SavedBuild] { workspace.savedBuilds }
    var activeBuildID: UUID? { workspace.activeBuildID }
    var configuration: BuildConfiguration { workspace.configuration }
    var activeBuild: SavedBuild? { savedBuilds.first { $0.id == activeBuildID } }
    var activeBuildName: String { activeBuild?.name ?? "New Build" }
    // This compares the draft with a named snapshot, not with the latest disk write.
    // An automatically kept draft can therefore still have unsaved named-build changes.
    var hasUnsavedChanges: Bool {
        configuration != (activeBuild?.configuration ?? BuildConfiguration())
    }
    var canSubmitName: Bool {
        canManageBuilds && !buildName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    var statusText: String {
        if availability == .choosingRecovery { return "Choose which recovery workspace to resume. Protection details are shown below." }
        switch draftPersistence {
        case .saving: return "Keeping the working draft on this device…"
        case .failed: return "Draft changes are open but have not been kept on this device."
        case .memoryOnly: return "Current edits exist only in memory. Keep the app open and retry protection."
        case .recoveryKept:
            return storageAvailable ? "Working draft kept separately for recovery · Primary save needs retrying."
                : "Current work is kept separately for recovery. Saved builds are still unavailable."
        case .unchanged: return availability == .loading ? "Loading local workspace…" : "Workspace storage needs attention."
        case .kept:
            if hasUnsavedChanges { return "Draft kept on this device · Changes not saved to a named build" }
            return activeBuildID == nil ? "Draft kept on this device · Choose components, then save your build." : "Named build and working draft kept on this device."
        }
    }

    var cpuID: String {
        get { configuration.cpuID }
        set { select(newValue, for: .cpu) }
    }
    var gpuID: String {
        get { configuration.gpuID }
        set { select(newValue, for: .gpu) }
    }
    var catalogParts: [Part] { catalog }
    var componentKinds: [PartKind] { PartKind.allCases }
    var selectedParts: [Part] { componentKinds.compactMap { selectedPart(for: $0) } }
    var selectedComponentCount: Int { componentKinds.filter { !configuration[$0].isEmpty }.count }

    func selectedPart(for kind: PartKind) -> Part? {
        catalogIndex.part(kind, id: configuration[kind])
    }

    func unavailableSelection(for kind: PartKind) -> String? {
        let id = configuration[kind]
        if !id.isEmpty && selectedPart(for: kind) == nil { return id }
        if let entry = configuration.transferRetention?.entries.first(where: { $0.category == kind.transferID }),
           entry.hasSelection, entry.namespace != PortableBuild.catalogNamespace {
            return "\(entry.namespace ?? "") / \(entry.productID ?? "") (unverified)"
        }
        return nil
    }

    func selectionLabel(for kind: PartKind) -> String {
        if let part = selectedPart(for: kind) { return part.name }
        if let id = unavailableSelection(for: kind) { return "Unavailable \(kind.title): \(id)" }
        return "Choose \(kind.title)"
    }

    var retainedTransferDetails: String? {
        guard let retained = configuration.transferRetention,
              let data = try? JSONEncoder().encode(retained) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    var compatibilityChecks: [CompatibilityCheck] {
        BuildCompatibility.evaluate(configuration, catalog: catalog)
    }

    func option(for id: String, kind: PartKind) -> PartOption? {
        guard let part = catalogIndex.part(kind, id: id) else { return nil }
        return PartOption(part: part, checks: BuildCompatibility.checks(for: part, in: configuration, catalog: catalogIndex))
    }

    func optionCount(for kind: PartKind) -> Int { partsByKind[kind]?.count ?? 0 }

    func quickOptions(for kind: PartKind) -> [PartOption] {
        var parts = quickParts[kind] ?? []
        if let selected = selectedPart(for: kind), !parts.contains(where: { $0.id == selected.id }) {
            parts.append(selected)
        }
        return parts.compactMap { option(for: $0.id, kind: kind) }
    }

    func options(for kind: PartKind) -> [PartOption] {
        // Cache complete candidate checks by their real input; quick controls and
        // selection validation never need to evaluate the whole expanded catalog.
        if optionConfiguration != configuration {
            optionCache = [:]
            optionConfiguration = configuration
        }
        if let options = optionCache[kind] { return options }
        let options = (partsByKind[kind] ?? []).compactMap { option(for: $0.id, kind: kind) }
        optionCache[kind] = options
        return options
    }

    func select(_ id: String, for kind: PartKind) {
        guard canEdit else { return }
        if !id.isEmpty {
            guard let option = option(for: id, kind: kind) else {
                validationMessage = "This component is unavailable. Your current selection has been kept."
                return
            }
            guard option.canSelect else {
                validationMessage = option.checks.first { $0.status == .incompatible }?.message
                return
            }
        }
        // A foreign imported reference can exist even when the local ID is empty.
        // Clearing that reference is a real edit and must still reach the subscript setter.
        let retainedSelection = configuration.transferRetention?.entries.contains { $0.category == kind.transferID && $0.hasSelection } == true
        guard configuration[kind] != id || (id.isEmpty && retainedSelection) else { return }
        validationMessage = nil
        operationFeedback = nil
        workspace.configuration[kind] = id
        revision += 1
        if !storageAvailable { hasScratchWork = true }
        persistDraft()
    }

    /// Only this owner appends imported snapshots. Resolve against the latest
    /// workspace inside the existing FIFO, rather than a parse-time workspace copy.
    func importBuild(_ configuration: BuildConfiguration, name: String) async throws -> UUID {
        guard canManageBuilds, !showingNamePrompt, !showingUnsavedChanges,
              !showingRecovery, !showingBackupConfirmation, BuildTransferCodec.validName(name) else { throw BuildTransferError.busy }
        isCommitting = true
        // The import caller needs the result of work submitted to the shared queue.
        // Resume this continuation exactly once, after either commit success or failure.
        return try await withCheckedThrowingContinuation { continuation in
            enqueue {
                defer { self.isCommitting = false }
                do {
                    guard let token = self.commitID else { throw BuildStoreError.changedOnDisk }
                    // Read the workspace when this queued operation starts, so earlier queued
                    // saves are included before the imported snapshot is appended.
                    var candidate = self.workspace
                    let saved = SavedBuild(id: UUID(), name: name, configuration: configuration)
                    candidate.savedBuilds.append(saved)
                    try await self.protectRecovery(self.workspace)
                    let outcome = try await self.store.save(candidate, replacing: token)
                    // The editor and active reference are unchanged; only append the snapshot.
                    self.workspace = outcome.workspace
                    self.persistedRevision = self.revision
                    self.draftPersistence = .kept
                    self.hasScratchWork = false
                    self.accept(outcome)
                    self.draftError = nil
                    self.commitError = nil
                    await self.updateRecoveryAfterCommit()
                    self.operationFeedback = OperationFeedback(message: String(localized: "Imported \(name) as a new saved build."))
                    continuation.resume(returning: saved.id)
                } catch {
                    self.commitError = String(localized: "The build was not imported. Your current work is still open. ") + error.localizedDescription
                    self.handleConflict(error)
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    func shareSnapshot(savedID: UUID? = nil) -> BuildShareSnapshot? {
        if let savedID {
            guard let saved = savedBuilds.first(where: { $0.id == savedID }) else { return nil }
            return BuildShareSnapshot(configuration: saved.configuration, title: saved.name, catalog: catalog)
        }
        return BuildShareSnapshot(configuration: configuration, title: activeBuild?.name ?? String(localized: "My PC Build"), catalog: catalog)
    }

    func save() {
        guard canManageBuilds, !showingNamePrompt, !showingUnsavedChanges else { return }
        if let activeBuild { saveSnapshot(name: activeBuild.name, asNew: false) }
        else { requestName(for: .save) }
    }

    func saveAsNew() {
        guard canManageBuilds, !showingNamePrompt, !showingUnsavedChanges else { return }
        requestName(for: .copy)
    }

    func newBuild() { requestSwitch(to: .newBuild) }
    func openBuild(_ id: UUID) { requestSwitch(to: .open(id)) }

    func cancelSwitch() {
        buildOperation = BuildOperation(outcome: .canceled)
        showingUnsavedChanges = false
        pendingSwitch = nil
    }

    /// Native dialogs can dismiss by tapping outside. Called after SwiftUI
    /// updates presentation, so a selected action can first claim its transition.
    func switchDialogDidDismiss() {
        guard !showingUnsavedChanges, !showingNamePrompt, !isCommitting else { return }
        if pendingSwitch != nil { buildOperation = BuildOperation(outcome: .canceled) }
        pendingSwitch = nil
    }

    func discardAndContinue() {
        guard canManageBuilds else { return }
        showingUnsavedChanges = false
        guard let action = pendingSwitch else { return }
        pendingSwitch = nil
        guard let candidate = switched(workspace, to: action) else { return }
        commit(candidate, message: switchMessage(action), operation: switchOutcome(action))
    }

    func saveAndContinue() {
        guard canManageBuilds, pendingSwitch != nil else { return }
        showingUnsavedChanges = false
        if let activeBuild { saveSnapshot(name: activeBuild.name, asNew: false, continuing: true) }
        else { requestName(for: .saveAndContinue) }
    }

    func cancelNaming() {
        guard !isCommitting else { return }
        showingNamePrompt = false
        namingAction = nil
        pendingSwitch = nil
    }

    func submitName() {
        guard let action = namingAction, canSubmitName else { return }
        saveSnapshot(name: buildName, asNew: action == .copy, continuing: action == .saveAndContinue)
    }

    private func requestName(for action: NamingAction) {
        operationFeedback = nil
        validationMessage = nil
        namingAction = action
        buildName = ""
        showingNamePrompt = true
    }

    private func requestSwitch(to action: SwitchAction) {
        guard canManageBuilds, !showingNamePrompt, !showingUnsavedChanges else { return }
        pendingSwitch = action
        if hasUnsavedChanges { showingUnsavedChanges = true }
        else { discardAndContinue() }
    }

    private func switched(_ source: BuildWorkspace, to action: SwitchAction) -> BuildWorkspace? {
        var candidate = source
        switch action {
        case .newBuild:
            candidate.configuration = BuildConfiguration()
            candidate.activeBuildID = nil
        case .open(let id):
            guard let saved = source.savedBuilds.first(where: { $0.id == id }) else {
                validationMessage = "This saved build could not be found. Your current configuration has been kept."
                return nil
            }
            // Unavailable IDs remain visible and removable; opening never sanitizes data.
            candidate.configuration = saved.configuration
            candidate.activeBuildID = saved.id
        }
        return candidate
    }

    private func switchOutcome(_ action: SwitchAction) -> BuildOperation.Outcome {
        switch action {
        case .newBuild: .openedNew
        case .open(let id): .opened(id)
        }
    }

    private func switchMessage(_ action: SwitchAction) -> String {
        switch action {
        case .newBuild: "New build opened."
        case .open(let id): "Opened \(savedBuilds.first { $0.id == id }?.name ?? "saved build")."
        }
    }

    private func saveSnapshot(name: String, asNew: Bool, continuing: Bool = false) {
        guard canManageBuilds else { return }
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        var candidate = workspace
        if !asNew, let index = candidate.savedBuilds.firstIndex(where: { $0.id == activeBuildID }) {
            candidate.savedBuilds[index].configuration = configuration
        } else {
            let build = SavedBuild(id: UUID(), name: name, configuration: configuration)
            candidate.savedBuilds.append(build)
            candidate.activeBuildID = build.id
        }
        let saved = candidate.savedBuilds.first { $0.id == candidate.activeBuildID }
        var operation = saved.map { BuildOperation.Outcome.saved($0) }
        var message = "Saved \(name)."
        // Save the departing build and switch the draft in one candidate workspace.
        // Writing two separate transactions could leave only half of Save and Continue applied.
        if continuing, let action = pendingSwitch {
            guard let transitioned = switched(candidate, to: action) else { return }
            candidate = transitioned
            operation = switchOutcome(action)
            message += " " + switchMessage(action)
        }
        pendingSwitch = nil
        commit(candidate, message: message, closesNaming: true, operation: operation)
    }

    /// Publishes a named save or build switch only after storage accepts the whole candidate workspace.
    private func commit(_ candidate: BuildWorkspace, message: String, closesNaming: Bool = false, operation: BuildOperation.Outcome? = nil) {
        guard canManageBuilds else { return }
        isCommitting = true
        operationFeedback = nil
        draftPersistence = .saving
        enqueue {
            defer { self.isCommitting = false }
            do {
                guard let id = self.commitID else { throw BuildStoreError.changedOnDisk }
                // Retain the pre-transition workspace if recovery alternatives exist.
                try await self.protectRecovery(self.workspace)
                let outcome = try await self.store.save(candidate, replacing: id)
                // The candidate becomes visible only after the primary save succeeds.
                // Until then, a failure leaves the original editor and saved-build list intact.
                self.workspace = outcome.workspace
                self.revision += 1
                self.persistedRevision = self.revision
                self.hasScratchWork = false
                if var archive = self.recovery {
                    archive.needsChoice = false
                    self.recovery = archive
                }
                self.accept(outcome)
                self.commitError = nil
                self.draftError = nil
                self.draftPersistence = .kept
                if closesNaming {
                    self.showingNamePrompt = false
                    self.namingAction = nil
                }
                await self.updateRecoveryAfterCommit()
                self.buildOperation = operation.map { BuildOperation(outcome: $0) }
                self.operationFeedback = OperationFeedback(message: message)
            } catch {
                self.buildOperation = BuildOperation(outcome: .failed)
                self.commitError = "Could not complete the operation. Your current configuration has been kept. \(error.localizedDescription)"
                self.draftPersistence = self.persistedRevision == self.revision ? .kept : .failed
                // Retrying a save must not unexpectedly replay a pending switch.
                if self.namingAction == .saveAndContinue { self.namingAction = .save }
                self.handleConflict(error)
            }
        }
    }

    /// Queues a captured draft; an older completion cannot mark newer edits as safely stored.
    private func persistDraft() {
        let candidate = workspace
        // For example, revision 4 may finish saving after the user has typed revision 5.
        // Remember which edit was submitted so revision 4 cannot mark revision 5 as kept.
        let submittedRevision = revision
        let primary = storageAvailable
        draftPersistence = .saving
        enqueue {
            do {
                if primary {
                    // Fetch the commit token inside the queue: the previous save may have
                    // replaced it while this draft was waiting. Recheck availability for the same reason.
                    guard let id = self.commitID, self.storageAvailable else { throw BuildStoreError.changedOnDisk }
                    try await self.protectRecovery(candidate)
                    let outcome = try await self.store.save(candidate, replacing: id)
                    self.accept(outcome)
                    self.persistedRevision = submittedRevision
                    self.hasScratchWork = false
                    if var archive = self.recovery, archive.needsChoice {
                        archive.needsChoice = false
                        self.recovery = archive
                        await self.updateRecoveryAfterCommit(candidate)
                    }
                } else {
                    try await self.protectRecovery(candidate, scratch: true)
                }
                if submittedRevision == self.revision {
                    self.draftError = nil
                    self.draftPersistence = primary ? .kept : .recoveryKept
                }
            } catch {
                self.draftError = primary
                    ? "Could not update the primary workspace. Your edits are still open. \(error.localizedDescription)"
                    : "Could not protect recovery work on this device. Your edits are still open. \(error.localizedDescription)"
                if submittedRevision == self.revision { self.draftPersistence = primary ? .failed : .memoryOnly }
                self.handleConflict(error)
                if primary {
                    do {
                        // A failed primary save can still protect this exact draft separately.
                        // That is recovery success, not permission to report the primary workspace as saved.
                        try await self.protectRecovery(candidate, scratch: true)
                        self.hasScratchWork = true
                        if submittedRevision == self.revision { self.draftPersistence = .recoveryKept }
                    } catch {
                        if submittedRevision == self.revision { self.draftPersistence = .memoryOnly }
                        self.recoveryError = "Separate draft protection also failed. Current edits exist only in memory. \(error.localizedDescription)"
                    }
                }
            }
        }
    }

    func retryDraftSave() {
        guard canEdit else { return }
        persistDraft()
    }

    /// Records primary success separately from backup maintenance, which can still need a retry.
    private func accept(_ outcome: WorkspaceCommit) {
        commitID = outcome.id
        backupWarning = outcome.backupNeedsRepair
            ? "Workspace kept successfully, but the backup could not be refreshed. Retry Backup to restore backup protection."
            : nil
    }

    private func handleConflict(_ error: any Error) {
        guard let storageError = error as? BuildStoreError else { return }
        switch storageError {
        case .changedOnDisk, .unsupportedVersion, .missingWorkspace, .invalidData, .readFailed:
            availability = .blocked
            hasScratchWork = true
            backupAvailable = false
            loadError = "Reload the stored workspace to resolve the storage issue. Your open work is kept separately when protection succeeds."
        case .writeFailed, .recoveryUnavailable:
            break
        }
    }

    func retryLoad() {
        guard !isCommitting, availability != .loading else { return }
        isCommitting = true
        enqueue {
            await self.load(initial: false)
            self.isCommitting = false
        }
    }

    /// Loads stored work and, when needed, retains both versions for an explicit recovery choice.
    private func load(initial: Bool) async {
        if initial {
            do { recovery = try await store.readRecovery() }
            catch {
                recoveryReadable = false
                recoveryError = "Separate recovery work could not be read. It has not been changed. \(error.localizedDescription)"
            }
        }
        do {
            let loaded = try await store.load()
            if initial { isNewInstallation = loaded.isNewInstallation && recovery == nil && recoveryReadable }
            accept(loaded)
            loadError = nil
            backupAvailable = false
            if hasScratchWork || recovery?.needsChoice == true {
                var archive = recovery ?? WorkspaceRecovery()
                if hasScratchWork { archive.updateCurrent(workspace) }
                _ = archive.retain(loaded.workspace, label: "Stored workspace")
                archive.needsChoice = true
                // Neither version is chosen yet. Clearing the active ID prevents future
                // recovery bookkeeping from treating one alternative as the user's decision.
                archive.activeID = nil
                recovery = archive
                availability = .choosingRecovery
                do {
                    guard recoveryReadable else { throw BuildStoreError.recoveryUnavailable }
                    try await store.writeRecovery(archive)
                    recoveryError = nil
                    if hasScratchWork { draftPersistence = .recoveryKept; draftError = nil }
                } catch {
                    recoveryError = "Both versions are open in memory, but recovery protection needs retrying before you resume. \(error.localizedDescription)"
                }
            } else {
                workspace = loaded.workspace
                persistedRevision = revision
                availability = .ready
                draftPersistence = .kept
                if !initial { operationFeedback = OperationFeedback(message: "Full stored workspace loaded.") }
            }
        } catch {
            availability = .blocked
            loadError = "Could not load saved builds. \(error.localizedDescription)"
            if initial, let archive = recovery {
                workspace = archive.drafts.first(where: { $0.id == archive.activeID })?.workspace
                    ?? archive.drafts.first?.workspace ?? BuildWorkspace()
                hasScratchWork = true
                draftPersistence = .recoveryKept
            }
            if case BuildStoreError.unsupportedVersion = error { backupAvailable = false }
            else { backupAvailable = await store.hasValidBackup() }
        }
    }

    /// Recovery data is written before primary transitions so that both choices
    /// survive an interruption. Existing unreadable recovery data is never replaced.
    private func protectRecovery(_ candidate: BuildWorkspace, scratch: Bool = false) async throws {
        // Leave unreadable recovery bytes untouched. A normal primary save may continue,
        // but recovery-only scratch protection must fail because it has no other write path.
        guard recoveryReadable else {
            if scratch { throw BuildStoreError.recoveryUnavailable }
            return
        }
        guard scratch || recovery != nil else { return }
        var archive = recovery ?? WorkspaceRecovery()
        archive.updateCurrent(candidate)
        if scratch { archive.needsChoice = true }
        recovery = archive
        try await store.writeRecovery(archive)
        recoveryError = nil
    }

    private func updateRecoveryAfterCommit(_ committed: BuildWorkspace? = nil) async {
        do { try await protectRecovery(committed ?? workspace) }
        catch {
            recoveryError = "The workspace committed, but its recovery record needs retrying. Other recovery work is still retained. \(error.localizedDescription)"
        }
    }

    func resumeRecovery(_ id: UUID) {
        guard canResumeRecovery, let selected = recovery?.drafts.first(where: { $0.id == id }), let primaryID = commitID else { return }
        isCommitting = true
        enqueue {
            defer { self.isCommitting = false }
            do {
                guard self.recoveryReadable else { throw BuildStoreError.recoveryUnavailable }
                var archive = self.recovery ?? WorkspaceRecovery()
                if self.availability == .ready {
                    _ = archive.retain(self.workspace, label: "Previously open workspace")
                }
                archive.needsChoice = true
                self.recovery = archive
                try await self.store.writeRecovery(archive)
                // First retain the alternatives above; then replace the primary with the chosen
                // whole workspace. Only a successful primary commit makes that choice active below.
                let outcome = try await self.store.save(selected.workspace, replacing: primaryID)
                self.workspace = outcome.workspace
                self.accept(outcome)
                self.revision += 1
                self.persistedRevision = self.revision
                self.hasScratchWork = false
                self.availability = .ready
                self.draftPersistence = .kept
                self.draftError = nil
                self.commitError = nil
                self.loadError = nil
                archive.activeID = id
                archive.needsChoice = false
                self.recovery = archive
                do {
                    try await self.store.writeRecovery(archive)
                    self.recoveryError = nil
                } catch {
                    self.recoveryError = "Workspace resumed successfully. Recovery bookkeeping needs retrying; both versions remain protected."
                }
                self.operationFeedback = OperationFeedback(message: "Recovery workspace resumed. Other versions remain in Recovery.")
            } catch {
                self.recoveryError = "Could not resume this workspace. Both versions have been kept. \(error.localizedDescription)"
                self.handleConflict(error)
            }
        }
    }

    func retryRecoveryProtection() {
        guard !isCommitting else { return }
        isCommitting = true
        enqueue {
            defer { self.isCommitting = false }
            do {
                if !self.recoveryReadable {
                    self.recovery = try await self.store.readRecovery()
                    self.recoveryReadable = true
                    if var archive = self.recovery {
                        // The recovered archive's active entry belongs to its
                        // earlier workspace, not this editor. Retain both before
                        // asking the user which whole workspace to resume.
                        archive.activeID = nil
                        archive.needsChoice = true
                        self.recovery = archive
                        self.hasScratchWork = true
                        await self.load(initial: false)
                        return
                    }
                }
                if let archive = self.recovery {
                    try await self.store.writeRecovery(archive)
                    if archive.drafts.contains(where: { $0.workspace == self.workspace }),
                       self.draftPersistence == .memoryOnly || self.draftPersistence == .failed {
                        self.draftPersistence = .recoveryKept
                        self.hasScratchWork = true
                        // A recovery-only retry cannot claim primary success.
                        if !self.storageAvailable { self.draftError = nil }
                    }
                }
                self.recoveryError = nil
            } catch { self.recoveryError = "Recovery protection still needs attention. \(error.localizedDescription)" }
        }
    }

    /// Called only after an explicit destructive confirmation in the recovery UI.
    func discardOtherRecoveryWorkspaces() {
        guard canManageBuilds, draftPersistence == .kept else { return }
        isCommitting = true
        enqueue {
            defer { self.isCommitting = false }
            do {
                guard let id = self.commitID else { throw BuildStoreError.changedOnDisk }
                let committed = try await self.store.save(self.workspace, replacing: id)
                self.accept(committed)
                // The current workspace has just committed successfully. Delete the separate
                // alternatives only after that save, so a failed commit cannot discard the fallback.
                try await self.store.removeRecovery()
                self.recovery = nil
                self.recoveryError = nil
            } catch { self.recoveryError = "Recovery work has not been discarded. \(error.localizedDescription)" }
        }
    }

    func restoreBackup() {
        guard !isCommitting, backupAvailable else { return }
        isCommitting = true
        enqueue {
            defer { self.isCommitting = false }
            do {
                if self.hasScratchWork { try await self.protectRecovery(self.workspace, scratch: true) }
                _ = try await self.store.restoreBackup()
                await self.load(initial: false)
            } catch { self.loadError = "Could not restore the backup. Original work has been kept. \(error.localizedDescription)" }
        }
    }

    func retryBackup() {
        guard canManageBuilds else { return }
        isCommitting = true
        enqueue {
            defer { self.isCommitting = false }
            do {
                try await self.store.repairBackup()
                self.backupWarning = nil
            } catch { self.backupWarning = "The workspace remains kept, but backup protection still needs retrying. \(error.localizedDescription)" }
        }
    }
}
