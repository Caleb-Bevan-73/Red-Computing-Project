// Checks portable build validation, retained metadata, and immutable sharing snapshots.
// Reading these checks: BuildSharingTests keeps its fixtures and expected outcomes together.
// Each case sets up its own scenario, performs the operation, then asserts the promised behavior.

import Foundation
import Testing
@testable import Red_Computing

@MainActor
struct BuildSharingTests {
    private let date = Date(timeIntervalSince1970: 1_700_000_000)

    private func encoded(_ configuration: BuildConfiguration = BuildConfiguration(cpuID: "7600"),
                         title: String = "Shared PC") throws -> Data {
        try BuildTransferCodec.data(configuration: configuration, title: title, sourceVersion: "1.0", date: date)
    }

    private func futureDocument() throws -> PortableBuild {
        // Require this prerequisite before continuing; failure stops the case rather than using invalid
        // setup data.
        var root = try #require(JSONDecoder().decode(TransferJSON.self, from: encoded()).object)
        root["futureRoot"] = .object(["flag": .bool(true), "exact": .number(Decimal(string: "123456789.123456789") ?? 0)])
        var entries = try #require(root["components"]?.array)
        var cpu = try #require(entries[0].object)
        cpu["entryExtension"] = .array([.string("retained"), .null])
        var reference = try #require(cpu["product"]?.object)
        reference["revisionHint"] = .string("future")
        cpu["product"] = .object(reference)
        entries[0] = .object(cpu)
        entries.append(.object([
            "category": .string("cooling"), "product": .object(["namespace": .string("example.catalog"), "id": .string("COOLER-7")]),
            "nameHint": .string("Sender cooler"), "custom": .object(["arbitraryURL": .string("https://untrusted.example/path")])
        ]))
        root["components"] = .array(entries)
        return try BuildTransferCodec.decode(JSONEncoder().encode(TransferJSON.object(root)))
    }

    // Verify the scenario: snapshot Uses Correct Source And Never Tracks Later Edits.
    @Test func snapshotUsesCorrectSourceAndNeverTracksLaterEdits() async throws {
        let store = MemoryBuildStore()
        // Exercise the workspace owner with this fixture’s dependencies instead of editing real user work.
        let owner = MyBuildsViewModel(store: store, catalog: ComponentCatalog.parts)
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await owner.waitForIdle()
        owner.cpuID = "7600"
        await owner.waitForIdle()
        owner.save()
        owner.buildName = "Original"
        owner.submitName()
        await owner.waitForIdle()
        // Require this prerequisite before continuing; failure stops the case rather than using invalid
        // setup data.
        let saved = try #require(owner.savedBuilds.first)
        owner.cpuID = "14600k"
        await owner.waitForIdle()
        let current = try #require(owner.shareSnapshot())
        let original = try #require(owner.shareSnapshot(savedID: saved.id))
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(current.configuration.cpuID == "14600k")
        #expect(original.configuration.cpuID == "7600")
        owner.gpuID = "4070s"
        await owner.waitForIdle()
        #expect(current.configuration.gpuID.isEmpty)
        #expect(original.configuration == saved.configuration)
        // Record the pre-action state so later assertions can detect changes that were not requested.
        let before = store.savedWorkspaces.count
        let preview = BuildShareViewModel(snapshot: original)
        preview.title = "Export only"
        preview.includeLinks = true
        #expect(preview.summary.contains("Export only"))
        #expect(owner.savedBuilds[0].name == "Original")
        #expect(store.savedWorkspaces.count == before)
    }

    // Verify the scenario: summary Enumerates Partial Unavailable And Source Matched Checks.
    @Test func summaryEnumeratesPartialUnavailableAndSourceMatchedChecks() throws {
        let snapshot = BuildShareSnapshot(configuration: BuildConfiguration(cpuID: "missing", gpuID: "4070s"),
                                          title: "Unicode 🖥️ café", catalog: ComponentCatalog.parts, date: date)
        let text = snapshot.summary(title: snapshot.title, includeLinks: false)
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(snapshot.rows.count == PartKind.allCases.count)
        #expect(text.contains("Unavailable component: missing"))
        #expect(text.contains("Not selected"))
        #expect(text.contains("GeForce RTX 4070 SUPER"))
        #expect(text.contains("not a fully verified PC"))
        #expect(!text.contains("https://"))
        #expect(!text.contains("FPS"))
        #expect(!text.contains("buildWorkspace"))
        #expect(snapshot.summary(title: snapshot.title, includeLinks: true).contains("https://www.nvidia.com"))
        let conflict = BuildShareSnapshot(configuration: BuildConfiguration(cpuID: "7600", motherboardID: "tuf-z790-plus-wifi"),
                                          title: "Conflict", catalog: ComponentCatalog.parts)
        #expect(conflict.outstandingChecks.contains { $0.contains("Incompatible") })
    }

    // Verify the scenario: encoding Is Deterministic And Contains Only The Intended Build.
    @Test func encodingIsDeterministicAndContainsOnlyTheIntendedBuild() throws {
        let first = try encoded(title: "私の PC 🖥️")
        let repeated = try encoded(title: "私の PC 🖥️")
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(first == repeated)
        // Decode actual transfer bytes before checking the result, exercising the document validation
        // boundary.
        let document = try BuildTransferCodec.decode(first)
        #expect(document.suggestedName == "私の PC 🖥️")
        #expect(document.retention.entries.map(\.category) == PartKind.allCases.map(\.transferID))
        #expect(document.retention.entries.first?.namespace == PortableBuild.catalogNamespace)
        let text = String(decoding: first, as: UTF8.self)
        for forbidden in ["savedBuilds", "activeBuildID", "workspace.json", "backup.json", "fullHD", "cpuID"] {
            #expect(!text.contains(forbidden))
        }
    }

    // Verify the scenario: unfamiliar Information Survives Real Store Editing Copy And Reexport.
    @Test func unfamiliarInformationSurvivesRealStoreEditingCopyAndReexport() async throws {
        // Create isolated workspace files for this scenario; the test owns their cleanup.
        let fixture = try WorkspaceTestFixture()
        // Run fixture cleanup when this scope exits, including an early exit caused by a thrown error.
        defer { fixture.cleanup() }
        let document = try futureDocument()
        let configuration = BuildTransferCodec.configuration(from: document)
        let store = fixture.store()
        let initial = try await store.load()
        // Give this fixture a fresh identity instead of depending on an existing persisted record.
        let original = SavedBuild(id: UUID(), name: "Future", configuration: configuration)
        _ = try await store.save(BuildWorkspace(savedBuilds: [original], configuration: configuration, activeBuildID: original.id),
                                 replacing: initial.id)
        // Exercise the workspace owner with this fixture’s dependencies instead of editing real user work.
        let owner = MyBuildsViewModel(store: fixture.store(), catalog: ComponentCatalog.parts)
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await owner.waitForIdle()
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(owner.configuration.transferRetention == document.retention)
        owner.gpuID = "4070s"
        await owner.waitForIdle()
        owner.saveAsNew()
        owner.buildName = "Future copy"
        owner.submitName()
        await owner.waitForIdle()
        let reloaded = try await fixture.store().load()
        #expect(reloaded.workspace.savedBuilds.count == 2)
        #expect(reloaded.workspace.savedBuilds[0] == original)
        let copy = reloaded.workspace.savedBuilds[1].configuration
        // Decode actual transfer bytes before checking the result, exercising the document validation
        // boundary.
        let exported = try BuildTransferCodec.decode(encoded(copy))
        #expect(exported.retention.rootFields == document.retention.rootFields)
        #expect(exported.retention.entries.first(where: { $0.category == "cooling" }) ==
                document.retention.entries.first(where: { $0.category == "cooling" }))
        #expect(exported.retention.entries.first(where: { $0.category == "cpu" })?.fields["entryExtension"] != nil)
        #expect(exported.retention.entries.first(where: { $0.category == "cpu" })?.product?["revisionHint"] == .string("future"))
        owner.cpuID = "14600k"
        await owner.waitForIdle()
        let editedWorkspace = try await fixture.store().load()
        let replaced = try BuildTransferCodec.decode(encoded(editedWorkspace.workspace.configuration))
        // Require this prerequisite before continuing; failure stops the case rather than using invalid
        // setup data.
        let editedCPU = try #require(replaced.retention.entries.first(where: { $0.category == "cpu" }))
        #expect(editedCPU.fields["entryExtension"] != nil)
        #expect(editedCPU.product?["revisionHint"] == .string("future"))
        #expect(editedCPU.productID == "14600k")
        #expect(editedCPU.namespace == PortableBuild.catalogNamespace)
        #expect(editedCPU.hint == nil)
        owner.select("", for: .cpu)
        await owner.waitForIdle()
        let removed = try BuildTransferCodec.decode(encoded(owner.configuration))
        #expect(removed.retention.entries.first(where: { $0.category == "cpu" })?.hasSelection == false)
        #expect(removed.retention.entries.first(where: { $0.category == "cpu" })?.fields["entryExtension"] != nil)
    }

    // Verify the scenario: foreign Reference Cannot Masquerade As Local Product And Can Be Removed.
    @Test func foreignReferenceCannotMasqueradeAsLocalProductAndCanBeRemoved() async throws {
        var document = try futureDocument()
        var entries = document.retention.entries
        entries[0].fields["product"] = .object(["namespace": .string("foreign.catalog"), "id": .string("7600")])
        document = PortableBuild(suggestedName: document.suggestedName, sourceVersion: document.sourceVersion,
                                 exportedAt: document.exportedAt,
                                 retention: TransferRetention(rootFields: document.retention.rootFields, entries: entries))
        let configuration = BuildTransferCodec.configuration(from: document)
        // Record whether the required condition holds; a failed expectation identifies the regression.
        #expect(configuration.cpuID.isEmpty)
        let snapshot = BuildShareSnapshot(configuration: configuration, title: "Foreign", catalog: ComponentCatalog.parts)
        #expect(snapshot.rows[0].unverified)
        #expect(snapshot.rows[0].resource == nil)
        // Exercise the workspace owner with this fixture’s dependencies instead of editing real user work.
        let owner = MyBuildsViewModel(store: MemoryBuildStore(), catalog: ComponentCatalog.parts)
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await owner.waitForIdle()
        let id = try await owner.importBuild(configuration, name: "Foreign")
        owner.openBuild(id)
        await owner.waitForIdle()
        #expect(owner.unavailableSelection(for: .cpu)?.contains("foreign.catalog") == true)
        owner.select("", for: .cpu)
        await owner.waitForIdle()
        #expect(owner.unavailableSelection(for: .cpu) == nil)
        #expect(try BuildTransferCodec.decode(encoded(owner.configuration)).retention.entries.first?.hasSelection == false)
    }

    // Verify the scenario: import Failure Retry And Repeated Confirmation Keep Dirty Editor.
    @Test func importFailureRetryAndRepeatedConfirmationKeepDirtyEditor() async throws {
        let store = MemoryBuildStore()
        // Exercise the workspace owner with this fixture’s dependencies instead of editing real user work.
        let owner = MyBuildsViewModel(store: store, catalog: ComponentCatalog.parts)
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await owner.waitForIdle()
        owner.gpuID = "4070s"
        await owner.waitForIdle()
        let draft = owner.configuration
        let preview = BuildImportViewModel(document: try futureDocument(), catalog: ComponentCatalog.parts)
        preview.name = "New imported build"
        store.failWrites = true
        await preview.confirm(using: owner)
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(preview.importedID == nil && preview.errorMessage != nil)
        #expect(owner.savedBuilds.isEmpty)
        #expect(owner.configuration == draft)
        store.failWrites = false
        await preview.confirm(using: owner)
        // Require this prerequisite before continuing; failure stops the case rather than using invalid
        // setup data.
        let id = try #require(preview.importedID)
        await preview.confirm(using: owner)
        #expect(owner.savedBuilds.count == 1)
        #expect(owner.savedBuilds.first?.id == id)
        #expect(owner.activeBuildID == nil && owner.configuration == draft && owner.hasUnsavedChanges)
        let independent = BuildImportViewModel(document: try futureDocument(), catalog: ComponentCatalog.parts)
        await independent.confirm(using: owner)
        #expect(owner.savedBuilds.count == 2)
        #expect(owner.savedBuilds.last?.id != id)
    }

    // Verify the scenario: failed Import Keeps Memory Only Draft And Reports Its Actual Protection.
    @Test func failedImportKeepsMemoryOnlyDraftAndReportsItsActualProtection() async throws {
        let store = MemoryBuildStore()
        // Exercise the workspace owner with this fixture’s dependencies instead of editing real user work.
        let owner = MyBuildsViewModel(store: store, catalog: ComponentCatalog.parts)
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await owner.waitForIdle()
        store.failWrites = true
        store.failRecoveryWrites = true
        owner.cpuID = "7600"
        await owner.waitForIdle()
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(owner.draftPersistence == .memoryOnly)
        let preview = BuildImportViewModel(document: try futureDocument(), catalog: ComponentCatalog.parts)
        await preview.confirm(using: owner)
        #expect(preview.importedID == nil && preview.errorMessage != nil)
        #expect(owner.savedBuilds.isEmpty && owner.configuration.cpuID == "7600")
        #expect(owner.draftPersistence == .memoryOnly && owner.draftError != nil)
        #expect(owner.commitError?.contains("still open") == true)
        #expect(owner.commitError?.contains("has been kept") == false)
        #expect(owner.operationFeedback == nil)
    }

    // Verify the scenario: queued Import Uses Latest Workspace And Rejects Repeated Submission.
    @Test func queuedImportUsesLatestWorkspaceAndRejectsRepeatedSubmission() async throws {
        let store = MemoryBuildStore()
        // Exercise the workspace owner with this fixture’s dependencies instead of editing real user work.
        let owner = MyBuildsViewModel(store: store, catalog: ComponentCatalog.parts)
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await owner.waitForIdle()
        let preview = BuildImportViewModel(document: try futureDocument(), catalog: ComponentCatalog.parts)
        owner.cpuID = "7600"
        await owner.waitForIdle()
        owner.save()
        owner.buildName = "Locally added after parsing"
        owner.submitName()
        await owner.waitForIdle()
        store.pauseNextWrite = true
        let task = Task { await preview.confirm(using: owner) }
        while store.suspendedWrite == nil { await Task.yield() }
        await preview.confirm(using: owner)
        store.suspendedWrite?.resume()
        store.suspendedWrite = nil
        await task.value
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(owner.savedBuilds.map(\.name) == ["Locally added after parsing", "Shared PC"])
        #expect(owner.configuration.cpuID == "7600")
    }

    // Verify the scenario: parser Rejects Ambiguity Multiplicity And Unsupported Semantics.
    @Test func parserRejectsAmbiguityMultiplicityAndUnsupportedSemantics() throws {
        let data = try encoded()
        // Require this prerequisite before continuing; failure stops the case rather than using invalid
        // setup data.
        let root = try #require(JSONDecoder().decode(TransferJSON.self, from: data).object)
        for (field, value) in [
            ("version", TransferJSON.number(999)), ("requiredFeatures", .array([.string("multi-slot")])),
            ("components", .array([.object(["category": .string("cpu"), "product": .null, "quantity": .number(2)])])),
            ("components", .array([.object(["category": .string("cpu"), "product": .null, "slot": .string("secondary")])])),
            ("components", .array([.object(["category": .string("cpu"), "product": .null]),
                                    .object(["category": .string("cpu"), "product": .null])])),
            ("components", .array([.object(["category": .string("../bad"), "product": .null])])),
            ("components", .array(Array(repeating: .object(["category": .string("cpu"), "product": .null]), count: 65)))
        ] {
            var invalid = root
            invalid[field] = value
            // Require the expected throwing outcome, checking the failure contract as well as ordinary
            // success.
            #expect(throws: (any Error).self) { try BuildTransferCodec.decode(JSONEncoder().encode(TransferJSON.object(invalid))) }
        }
        let duplicate = Data(#"{"format":"first","format":"second"}"#.utf8)
        #expect(throws: (any Error).self) { try BuildTransferCodec.decode(duplicate) }
        #expect(throws: (any Error).self) { try BuildTransferCodec.decode(Data("not JSON".utf8)) }
    }

    // Verify the scenario: parser Limits Bytes Depth Strings And Numeric Precision.
    @Test func parserLimitsBytesDepthStringsAndNumericPrecision() throws {
        // Require the expected throwing outcome, checking the failure contract as well as ordinary success.
        #expect(throws: (any Error).self) { try BuildTransferCodec.decode(Data(repeating: 32, count: 262_145)) }
        for text in [
            String(repeating: "[", count: 18) + "0" + String(repeating: "]", count: 18),
            "\"" + String(repeating: "x", count: 4_097) + "\"",
            "123456789012345678901234567890123456789012345",
            "1e-999", "1e999"
        ] {
            #expect(throws: (any Error).self) {
                var scanner = try TransferJSONGuard(data: Data(text.utf8))
                try scanner.validate()
            }
        }
        #expect(throws: (any Error).self) { try encoded(BuildConfiguration()) }
    }

    // Verify the scenario: accepted Retention Reserves Room For Known Category Edits.
    @Test func acceptedRetentionReservesRoomForKnownCategoryEdits() throws {
        // Require this prerequisite before continuing; failure stops the case rather than using invalid
        // setup data.
        var root = try #require(JSONDecoder().decode(TransferJSON.self, from: encoded()).object)
        let entries = (0..<58).map { index in
            TransferJSON.object(["category": .string("future-\(index)"),
                "product": .object(["namespace": .string("example.catalog"), "id": .string("part")])])
        }
        root["components"] = .array(entries)
        // Decode actual transfer bytes before checking the result, exercising the document validation
        // boundary.
        let accepted = try BuildTransferCodec.decode(JSONEncoder().encode(TransferJSON.object(root)))
        var configuration = BuildTransferCodec.configuration(from: accepted)
        configuration[.cpu] = "7600"
        let exported = try BuildTransferCodec.decode(encoded(configuration))
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(exported.retention.entries.count == 64)
        #expect(exported.retention.entries.filter { PartKind.transferKind($0.category) == nil }.count == 58)
        root["components"] = .array(entries + [.object(["category": .string("one-more"), "product": .null])])
        #expect(throws: BuildTransferError.self) {
            try BuildTransferCodec.decode(JSONEncoder().encode(TransferJSON.object(root)))
        }
        root["components"] = .array(entries)
        root["bulky"] = .array(Array(repeating: .string(String(repeating: "x", count: 4_000)), count: 46))
        let nearLimit = try BuildTransferCodec.decode(JSONEncoder().encode(TransferJSON.object(root)))
        var edited = BuildTransferCodec.configuration(from: nearLimit)
        var names: [String: String] = [:]
        for kind in PartKind.allCases {
            edited[kind] = kind.transferID
            names[kind.transferID] = String(repeating: "n", count: 4_096)
        }
        let nearLimitExport = try BuildTransferCodec.data(configuration: edited, title: "Edited", sourceVersion: "1", date: date, names: names)
        #expect(try BuildTransferCodec.decode(nearLimitExport).retention.rootFields == nearLimit.retention.rootFields)
        root["bulky"] = .array(Array(repeating: .string(String(repeating: "x", count: 4_000)), count: 51))
        #expect(throws: BuildTransferError.self) {
            try BuildTransferCodec.decode(JSONEncoder().encode(TransferJSON.object(root)))
        }
    }

    // Verify the scenario: dense Extensions Leave Room For Normal Selections.
    @Test func denseExtensionsLeaveRoomForNormalSelections() throws {
        // Require this prerequisite before continuing; failure stops the case rather than using invalid
        // setup data.
        var root = try #require(JSONDecoder().decode(TransferJSON.self, from: encoded()).object)
        root["components"] = .array([.object([
            "category": .string("cooling"),
            "product": .object(["namespace": .string("example.catalog"), "id": .string("cooler")])
        ])])
        root["dense"] = .array(Array(repeating: .null, count: 8_170))
        let denseData = try JSONEncoder().encode(TransferJSON.object(root))
        // Require the expected throwing outcome, checking the failure contract as well as ordinary success.
        #expect(throws: BuildTransferError.self) { try BuildTransferCodec.decode(denseData) }
        // Tightening transfer admission must not make existing local records unreadable.
        let legacyRetention = TransferRetention(rootFields: ["dense": root["dense"] ?? .null],
            entries: [PortableComponent(fields: try #require(root["components"]?.array?.first?.object))])
        try BuildTransferCodec.validateRetention(legacyRetention)
        root["dense"] = .array(Array(repeating: .null, count: 8_049))
        // Decode actual transfer bytes before checking the result, exercising the document validation
        // boundary.
        let document = try BuildTransferCodec.decode(JSONEncoder().encode(TransferJSON.object(root)))
        var configuration = BuildTransferCodec.configuration(from: document)
        for kind in PartKind.allCases { configuration[kind] = kind.transferID }
        let names = Dictionary(uniqueKeysWithValues: PartKind.allCases.map { ($0.transferID, "Local product") })
        let data = try BuildTransferCodec.data(configuration: configuration, title: "Edited", sourceVersion: "1", date: date, names: names)
        let exported = try BuildTransferCodec.decode(data)
        #expect(exported.retention.rootFields == document.retention.rootFields)
        // Old local byte budgeting omitted missing-category placeholders as well.
        var legacyFields: [String: TransferJSON] = [
            "payload": .array(Array(repeating: .string(String(repeating: "x", count: 4_000)), count: 49)),
            "padding": .string("")
        ]
        let legacyEntries = legacyRetention.entries.map { TransferJSON.object($0.fields) }
        let oldProjection = TransferJSON.object(["root": .object(legacyFields), "entries": .array(legacyEntries)])
        let padding = BuildTransferCodec.maximumRetentionBytes - (try JSONEncoder().encode(oldProjection).count)
        #expect((0...4_096).contains(padding))
        legacyFields["padding"] = .string(String(repeating: "x", count: max(0, padding)))
        let byteBoundary = TransferRetention(rootFields: legacyFields, entries: legacyRetention.entries)
        try BuildTransferCodec.validateRetention(byteBoundary)
        #expect(throws: BuildTransferError.self) {
            try BuildTransferCodec.validateRetention(byteBoundary, reservingExportRoom: true)
        }
    }

    // Verify the scenario: attachment Is An Independent Sanitized Copy And Survives Preview Dismissal.
    @Test func attachmentIsAnIndependentSanitizedCopyAndSurvivesPreviewDismissal() async throws {
        let configuration = BuildConfiguration(cpuID: "7600")
        let attachment = try await BuildTransferFiles.shared.prepare(configuration: configuration, title: "../../My 🖥 PC",
            sourceVersion: "1.0", date: date, names: [:])
        defer { try? FileManager.default.removeItem(at: attachment.url.deletingLastPathComponent()) }
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(attachment.url.pathExtension == "redbuild")
        #expect(!attachment.url.lastPathComponent.contains("/"))
        let document = try await BuildTransferFiles.shared.read(attachment.url)
        #expect(BuildTransferCodec.configuration(from: document).cpuID == "7600")
        #expect(FileManager.default.fileExists(atPath: attachment.url.path))
        #expect(!attachment.url.path.contains("Workspace/workspace.json"))
    }

    // Verify the scenario: version One Files Load And New Writes Protect Retention From Old Writers.
    @Test func versionOneFilesLoadAndNewWritesProtectRetentionFromOldWriters() async throws {
        // Create isolated workspace files for this scenario; the test owns their cleanup.
        let fixture = try WorkspaceTestFixture()
        // Run fixture cleanup when this scope exits, including an early exit caused by a thrown error.
        defer { fixture.cleanup() }
        // Give this fixture a fresh identity instead of depending on an existing persisted record.
        let id = UUID()
        let old: [String: Any] = [
            "version": 1, "id": id.uuidString,
            "workspace": ["savedBuilds": [], "configuration": ["cpuID": "7600", "gpuID": "4070s"]]
        ]
        try FileManager.default.createDirectory(at: fixture.directory, withIntermediateDirectories: true)
        // Construct the wire-level JSON fixture so the case controls its exact fields and malformed-input
        // conditions.
        let original = try JSONSerialization.data(withJSONObject: old)
        try original.write(to: fixture.directory.appendingPathComponent("workspace.json"))
        let store = fixture.store()
        let loaded = try await store.load()
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(loaded.workspace.configuration.cpuID == "7600")
        var workspace = loaded.workspace
        workspace.savedBuilds.append(SavedBuild(id: UUID(), name: "Imported", configuration:
            BuildTransferCodec.configuration(from: try futureDocument())))
        _ = try await store.save(workspace, replacing: loaded.id)
        let newData = try Data(contentsOf: fixture.directory.appendingPathComponent("workspace.json"))
        // Require this prerequisite before continuing; failure stops the case rather than using invalid
        // setup data.
        let root = try #require(JSONDecoder().decode(TransferJSON.self, from: newData).object)
        #expect(root["version"] == .number(2))
        #expect(try Data(contentsOf: fixture.directory.appendingPathComponent("backup.json")) == original)
        let reopened = try await fixture.store().load()
        #expect(reopened.workspace == workspace)
    }

    // Verify the scenario: incoming Callbacks Are Bounded And Require Explicit Confirmation.
    @Test func incomingCallbacksAreBoundedAndRequireExplicitConfirmation() async throws {
        // Give this fixture a fresh identity instead of depending on an existing persisted record.
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let first = directory.appendingPathComponent("first.redbuild")
        let second = directory.appendingPathComponent("second.redbuild")
        try encoded(title: "First").write(to: first)
        try encoded(title: "Second").write(to: second)
        // Exercise the workspace owner with this fixture’s dependencies instead of editing real user work.
        let owner = MyBuildsViewModel(store: MemoryBuildStore(), catalog: ComponentCatalog.parts)
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await owner.waitForIdle()
        let routing = BuildTransferViewModel()
        routing.receive(first, workspace: owner)
        routing.receive(first, workspace: owner)
        routing.receive(second, workspace: owner)
        while routing.isReading { await Task.yield() }
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(routing.incoming?.name == "First")
        #expect(routing.notice != nil)
        #expect(owner.savedBuilds.isEmpty)
        routing.incoming = nil
        routing.didDismiss()
        #expect(owner.savedBuilds.isEmpty)
        routing.receive(second, workspace: owner)
        while routing.isReading { await Task.yield() }
        #expect(routing.incoming?.name == "Second")
        routing.incoming = nil
        routing.showingFileImporter = true
        routing.receive(first, workspace: owner)
        #expect(!routing.isReading && routing.incoming == nil)
        routing.showingFileImporter = false
        owner.showingRecovery = true
        routing.receive(first, workspace: owner)
        #expect(!routing.isReading && routing.incoming == nil)
        owner.showingRecovery = false
        owner.showingBackupConfirmation = true
        routing.receive(first, workspace: owner)
        #expect(!routing.isReading && routing.incoming == nil)
    }

    // Verify the scenario: incoming Preview Uses The Workspace Catalog.
    @Test func incomingPreviewUsesTheWorkspaceCatalog() async throws {
        // Give this fixture a fresh identity instead of depending on an existing persisted record.
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("workspace-catalog.redbuild")
        let configuration = BuildConfiguration(cpuID: "partner-cpu", gpuID: "4070s")
        try encoded(configuration).write(to: url)
        let part = Part(id: "partner-cpu", name: "Workspace processor", kind: .cpu,
                        detail: "Catalog extension fixture", technology: "", resource: "")
        let store = MemoryBuildStore()
        // Exercise the workspace owner with this fixture’s dependencies instead of editing real user work.
        let owner = MyBuildsViewModel(store: store, catalog: [part])
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await owner.waitForIdle()
        let writes = store.savedWorkspaces.count
        let routing = BuildTransferViewModel()
        routing.receive(url, workspace: owner)
        while routing.isReading { await Task.yield() }

        // Require this prerequisite before continuing; failure stops the case rather than using invalid
        // setup data.
        let incoming = try #require(routing.incoming)
        let processor = try #require(incoming.preview.rows.first { $0.id == PartKind.cpu.transferID })
        let gpu = try #require(incoming.preview.rows.first { $0.id == PartKind.gpu.transferID })
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(processor.selection == part.name && !processor.unverified)
        #expect(gpu.unverified, "Bundled products absent from this workspace must remain unavailable")
        #expect(owner.configuration == BuildConfiguration() && owner.savedBuilds.isEmpty)
        #expect(store.savedWorkspaces.count == writes, "Previewing must not save or replace the draft")

        await incoming.confirm(using: owner)
        let savedID = try #require(incoming.importedID)
        let saved = try #require(owner.shareSnapshot(savedID: savedID))
        #expect(saved.rows.first { $0.id == PartKind.cpu.transferID }?.selection == processor.selection)
        #expect(saved.rows.first { $0.id == PartKind.gpu.transferID }?.unverified == true)
        #expect(owner.configuration == BuildConfiguration())
    }

    // Verify the scenario: backup Warning Still Reports Successful Independent Import.
    @Test func backupWarningStillReportsSuccessfulIndependentImport() async throws {
        let store = MemoryBuildStore()
        // Exercise the workspace owner with this fixture’s dependencies instead of editing real user work.
        let owner = MyBuildsViewModel(store: store, catalog: ComponentCatalog.parts)
        // Wait for queued workspace work before asserting its result; scheduling a save is not the same as
        // completing it.
        await owner.waitForIdle()
        store.backupNeedsRepair = true
        let incoming = BuildImportViewModel(document: try futureDocument(), catalog: ComponentCatalog.parts)
        await incoming.confirm(using: owner)
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(incoming.importedID != nil && incoming.errorMessage == nil)
        #expect(owner.backupWarning != nil)
        #expect(owner.configuration == BuildConfiguration())
        #expect(owner.activeBuildID == nil)
    }

    // Verify the scenario: recovery Version One Retains Transfer Data After Version Two Write.
    @Test func recoveryVersionOneRetainsTransferDataAfterVersionTwoWrite() async throws {
        // Create isolated workspace files for this scenario; the test owns their cleanup.
        let fixture = try WorkspaceTestFixture()
        // Run fixture cleanup when this scope exits, including an early exit caused by a thrown error.
        defer { fixture.cleanup() }
        let configuration = BuildTransferCodec.configuration(from: try futureDocument())
        var recovery = WorkspaceRecovery()
        recovery.version = 1
        recovery.activeID = recovery.retain(BuildWorkspace(configuration: configuration), label: "Retained recovery")
        try FileManager.default.createDirectory(at: fixture.directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(recovery).write(to: fixture.directory.appendingPathComponent("recovery.json"))
        let store = fixture.store()
        // Require this prerequisite before continuing; failure stops the case rather than using invalid
        // setup data.
        let read = try #require(try await store.readRecovery())
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(read.drafts.first?.workspace.configuration.transferRetention == configuration.transferRetention)
        try await store.writeRecovery(read)
        let data = try Data(contentsOf: fixture.directory.appendingPathComponent("recovery.json"))
        let root = try #require(JSONDecoder().decode(TransferJSON.self, from: data).object)
        #expect(root["version"] == .number(2))
        #expect(try await fixture.store().readRecovery()?.drafts == read.drafts)
    }

    // Verify the scenario: preparation Failure Is Retryable And Does Not Mutate Snapshot.
    @Test func preparationFailureIsRetryableAndDoesNotMutateSnapshot() async {
        let preview = BuildShareViewModel(snapshot: BuildShareSnapshot(configuration: BuildConfiguration(cpuID: "invalid/id"),
                                                                       title: "Test", catalog: []))
        await preview.prepareFile()
        // Compare actual and expected values; the equality check is an assertion, not an assignment.
        #expect(preview.attachment == nil && preview.preparationError != nil)
        preview.title = "Retry"
        await preview.prepareFile()
        #expect(preview.preparationError != nil)
        #expect(preview.snapshot.configuration.cpuID == "invalid/id")
    }
}
