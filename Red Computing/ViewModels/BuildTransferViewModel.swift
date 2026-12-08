// Coordinates import previews and export preparation before the workspace commits a change.

import Foundation
import Observation

@MainActor
@Observable
final class BuildShareViewModel: Identifiable {
    let id = UUID()
    let snapshot: BuildShareSnapshot
    var title: String { didSet { attachment = nil; preparationError = nil; copyFeedback = nil } }
    var includeLinks = false { didSet { copyFeedback = nil } }
    private(set) var attachment: BuildTransferAttachment?
    private(set) var preparationError: String?
    private(set) var isPreparing = false
    var copyFeedback: String?

    init(snapshot: BuildShareSnapshot) {
        self.snapshot = snapshot
        title = snapshot.title
    }

    var validTitle: Bool { BuildTransferCodec.validName(title.trimmingCharacters(in: .whitespacesAndNewlines)) }
    var summary: String { snapshot.summary(title: title, includeLinks: includeLinks) }

    func prepareFile() async {
        guard !isPreparing, validTitle, snapshot.hasSelections else { return }
        isPreparing = true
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
            guard title == submittedTitle else { return }
            attachment = file
            preparationError = nil
        } catch {
            if title == submittedTitle { preparationError = error.localizedDescription }
        }
    }
}

@MainActor
@Observable
final class BuildImportViewModel: Identifiable {
    let id = UUID()
    let document: PortableBuild
    let configuration: BuildConfiguration
    let preview: BuildShareSnapshot
    var name: String
    private(set) var isImporting = false
    private(set) var importedID: UUID?
    private(set) var errorMessage: String?

    init(document: PortableBuild, catalog: [Part]) {
        self.document = document
        configuration = BuildTransferCodec.configuration(from: document)
        name = document.suggestedName
        preview = BuildShareSnapshot(configuration: configuration, title: document.suggestedName, catalog: catalog)
    }

    var validName: Bool { BuildTransferCodec.validName(name.trimmingCharacters(in: .whitespacesAndNewlines)) }
    var canSubmit: Bool { !isImporting && importedID == nil && validName }

    func confirm(using workspace: MyBuildsViewModel) async {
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
    private(set) var isReading = false
    var notice: String?
    var retryURL: URL?
    var showingFileImporter = false
    @ObservationIgnored private var deliveryURL: URL?

    var hasPresentation: Bool { share != nil || incoming != nil || isReading }

    func showShare(_ snapshot: BuildShareSnapshot?, workspace: MyBuildsViewModel) {
        guard !hasPresentation, !showingFileImporter, !workspace.showingNamePrompt, !workspace.showingUnsavedChanges,
              !workspace.showingRecovery, !workspace.showingBackupConfirmation,
              !workspace.isCommitting, let snapshot else { notice = BuildTransferError.busy.localizedDescription; return }
        share = BuildShareViewModel(snapshot: snapshot)
        notice = nil
    }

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
        deliveryURL = url
        retryURL = url
        isReading = true
        notice = nil
        Task {
            defer { isReading = false }
            do {
                let document = try await BuildTransferFiles.shared.read(url)
                incoming = BuildImportViewModel(document: document, catalog: workspace.catalogParts)
                retryURL = nil
            } catch { notice = error.localizedDescription }
        }
    }

    func didDismiss() {
        deliveryURL = nil
    }
}
