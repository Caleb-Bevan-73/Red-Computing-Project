// Coordinates import previews and export preparation before the workspace commits a change.
// Manage sharing snapshots, import previews, and the transfer presentation lifecycle.
// File preparation and import confirmation are explicit operations; dismissing a preview is not a commit.

import Foundation
import Observation

// Observation makes properties read by a view participate in its automatic UI updates.
@MainActor
@Observable
final class BuildShareViewModel: Identifiable {
    // Identifies this value within its owning collection or stored snapshot.
    let id = UUID()
    let snapshot: BuildShareSnapshot
    // Text used as the visible title or control label for this value.
    var title: String { didSet { attachment = nil; preparationError = nil; copyFeedback = nil } }
    // Whether optional product source links should be included in the shared summary.
    var includeLinks = false { didSet { copyFeedback = nil } }
    // Prepared transferable file value used by the system sharing action.
    private(set) var attachment: BuildTransferAttachment?
    // Feedback from preparing an export attachment rather than from the system share interface.
    private(set) var preparationError: String?
    // Busy state while an editable build attachment is being prepared.
    private(set) var isPreparing = false
    // Short confirmation shown after copying the current summary.
    var copyFeedback: String?

    // Capture the supplied snapshot or decoded document and prepare the corresponding transfer presentation
    // state.
    init(snapshot: BuildShareSnapshot) {
        self.snapshot = snapshot
        title = snapshot.title
    }

    var validTitle: Bool { BuildTransferCodec.validName(title.trimmingCharacters(in: .whitespacesAndNewlines)) }
    var summary: String { snapshot.summary(title: title, includeLinks: includeLinks) }

    // Prepare the editable attachment from the current sharing snapshot and publish a readable failure if
    // creation fails.
    func prepareFile() async {
        guard !isPreparing, validTitle, snapshot.hasSelections else { return }
        isPreparing = true
        // Freeze the title that names this asynchronous export; a later edit must invalidate its prepared
        // attachment.
        let submittedTitle = title
        defer { isPreparing = false }
        do {
            // Export name hints only for resolved local rows. An unfamiliar sender's
            // hint must not become newly endorsed catalog information in our exported file.
            let names = Dictionary(uniqueKeysWithValues: snapshot.rows.compactMap { row -> (String, String)? in
                guard let kind = PartKind.transferKind(row.id), !snapshot.configuration[kind].isEmpty,
                      !row.unverified else { return nil }
                return (snapshot.configuration[kind], row.selection)
            })
            let file = try await BuildTransferFiles.shared.prepare(configuration: snapshot.configuration,
                title: submittedTitle.trimmingCharacters(in: .whitespacesAndNewlines),
                sourceVersion: snapshot.sourceVersion, date: snapshot.generatedAt, names: names)
            // File preparation suspends; discard this result if the export title changed while waiting.
            // Discard an attachment prepared for an older title instead of publishing it under the new
            // text.
            guard title == submittedTitle else { return }
            attachment = file
            preparationError = nil
        } catch {
            if title == submittedTitle { preparationError = error.localizedDescription }
        }
    }
}

// Observation makes properties read by a view participate in its automatic UI updates.
@MainActor
@Observable
final class BuildImportViewModel: Identifiable {
    // Identifies this value within its owning collection or stored snapshot.
    let id = UUID()
    let document: PortableBuild
    // Current configuration value used by this part of the build workflow.
    let configuration: BuildConfiguration
    let preview: BuildShareSnapshot
    // Readable name kept separately from the identifier used to resolve this record.
    var name: String
    // Busy state while an explicitly confirmed import awaits its workspace transaction.
    private(set) var isImporting = false
    // Identity returned for the newly saved imported build after a successful transaction.
    private(set) var importedID: UUID?
    // Readable error feedback exposed to the interface rather than raw internal state.
    private(set) var errorMessage: String?

    // Capture the supplied snapshot or decoded document and prepare the corresponding transfer presentation
    // state.
    init(document: PortableBuild, catalog: [Part]) {
        self.document = document
        configuration = BuildTransferCodec.configuration(from: document)
        name = document.suggestedName
        preview = BuildShareSnapshot(configuration: configuration, title: document.suggestedName, catalog: catalog)
    }

    var validName: Bool { BuildTransferCodec.validName(name.trimmingCharacters(in: .whitespacesAndNewlines)) }
    var canSubmit: Bool { !isImporting && importedID == nil && validName }

    // Commit an import only after explicit confirmation; retain the preview and name when the operation
    // fails.
    func confirm(using workspace: MyBuildsViewModel) async {
        // Reject a duplicate or invalid import confirmation before marking the preview busy.
        guard canSubmit else { return }
        isImporting = true
        defer { isImporting = false }
        do {
            importedID = try await workspace.importBuild(configuration, name: name.trimmingCharacters(in: .whitespacesAndNewlines))
            errorMessage = nil
        } catch { errorMessage = error.localizedDescription }
    }
}

/// One pending input/preview across cold launch, Files and explicit file import.
/// It coordinates presentation only; the existing workspace owner commits imports.
@MainActor
@Observable
final class BuildTransferViewModel {
    var share: BuildShareViewModel?
    var incoming: BuildImportViewModel?
    // Busy state while an incoming document is being read and checked.
    private(set) var isReading = false
    var notice: String?
    // Incoming file location retained for a user-requested retry.
    var retryURL: URL?
    var showingFileImporter = false
    // Current file-delivery request retained until the transfer flow handles it.
    @ObservationIgnored private var deliveryURL: URL?

    var hasPresentation: Bool { share != nil || incoming != nil || isReading }

    // Capture a sharing snapshot only when another transfer presentation is not already active.
    func showShare(_ snapshot: BuildShareSnapshot?, workspace: MyBuildsViewModel) {
        guard !hasPresentation, !showingFileImporter, !workspace.showingNamePrompt, !workspace.showingUnsavedChanges,
              !workspace.showingRecovery, !workspace.showingBackupConfirmation,
              !workspace.isCommitting, let snapshot else { notice = BuildTransferError.busy.localizedDescription; return }
        share = BuildShareViewModel(snapshot: snapshot)
        notice = nil
    }

    // Read and validate an incoming URL, then prepare an import preview rather than automatically changing
    // saved builds.
    func receive(_ url: URL, workspace: MyBuildsViewModel) {
        // The system can deliver the same file while its preview is already open.
        // Ignore that duplicate now; didDismiss clears the marker so reopening later is allowed.
        if deliveryURL == url && hasPresentation { return }
        guard !hasPresentation, !showingFileImporter, !workspace.showingNamePrompt, !workspace.showingUnsavedChanges,
              !workspace.showingRecovery, !workspace.showingBackupConfirmation, !workspace.isCommitting else {
            notice = BuildTransferError.busy.localizedDescription
            return
        }
        // Claim the pending delivery before starting asynchronous file access.
        // Keep the retry URL until reading succeeds so a temporary file-provider failure is recoverable.
        // Claim this input before asynchronous reading so duplicate deliveries can be recognized while its
        // preview is pending.
        deliveryURL = url
        retryURL = url
        isReading = true
        notice = nil
        Task {
            defer { isReading = false }
            do {
                let document = try await BuildTransferFiles.shared.read(url)
                // Publish a preview after validation; only its explicit confirm action may ask the
                // workspace to save an imported build.
                incoming = BuildImportViewModel(document: document, catalog: workspace.catalogParts)
                retryURL = nil
            } catch { notice = error.localizedDescription }
        }
    }

    // Clear the handled-delivery marker so a later explicit open of the same file can start a new preview.
    func didDismiss() {
        deliveryURL = nil
    }
}
