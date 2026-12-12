// Validates portable build files and preserves supported unknown fields without executing them.
// Translate bounded portable documents into local selections and back into JSON.
// Unknown optional fields are retained; unsupported requirements and malformed input are rejected.

import Foundation

/// Public wire format, deliberately independent of private workspace envelopes.
nonisolated enum BuildTransferCodec {
    // Upper bound on transferred component entries, including unfamiliar optional categories.
    static let maximumEntries = 64
    // Budget reserved for optional transfer metadata before known export fields are added.
    static let maximumRetentionBytes = 196_608
    private static let reserved = ["format", "version", "sourceAppVersion", "exportedAt", "name", "components", "requiredFeatures"]

    // Preflight untrusted bytes before decoding, then check format controls, component entries, and
    // retention budgets.
    /// Checks resource limits before decoding and rejects required features this app cannot honor.
    static func decode(_ data: Data) throws -> PortableBuild {
        do {
            // Apply byte, nesting, key, and node limits before recursive Codable decoding allocates the
            // document graph.
            var guarder = try TransferJSONGuard(data: data)
            try guarder.validate()
            guard let root = try JSONDecoder().decode(TransferJSON.self, from: data).object,
                  root["format"]?.string == PortableBuild.format else { throw BuildTransferError.malformed }
            guard root["version"] == .number(1) else { throw BuildTransferError.unsupported }
            if let required = root["requiredFeatures"] {
                guard required == .array([]) else { throw BuildTransferError.unsupported }
            }
            guard let name = root["name"]?.string, validName(name),
                  let source = root["sourceAppVersion"]?.string, !source.isEmpty, source.utf8.count <= 128,
                  let date = root["exportedAt"]?.string, ISO8601DateFormatter().date(from: date) != nil,
                  let components = root["components"]?.array else { throw BuildTransferError.malformed }
            let entries = try components.map { value -> PortableComponent in
                guard let fields = value.object else { throw BuildTransferError.malformed }
                return PortableComponent(fields: fields)
            }
            try validate(entries)
            guard entries.contains(where: \.hasSelection) else { throw BuildTransferError.empty }
            // Known control fields are regenerated on export. Keep only unfamiliar root
            // fields here so sender metadata cannot overwrite the format, name, or selections.
            // Keep only optional fields this format version does not own; known control fields are rebuilt
            // on export.
            let extras = root.filter { !reserved.contains($0.key) }
            let retention = TransferRetention(rootFields: extras, entries: entries)
            try validateRetention(retention, reservingExportRoom: true)
            return PortableBuild(suggestedName: name, sourceVersion: source, exportedAt: date, retention: retention)
        } catch let error as BuildTransferError { throw error }
        catch { throw BuildTransferError.malformed }
    }

    // Check entry count, category uniqueness, and product reference shapes without guessing missing
    // identifiers.
    static func validate(_ entries: [PortableComponent]) throws {
        // Reserve all supported category positions so an accepted file can be
        // edited and re-exported without dropping an unfamiliar entry.
        guard entries.count <= maximumEntries,
              entries.filter({ PartKind.transferKind($0.category) == nil }).count <= maximumEntries - PartKind.allCases.count
        else { throw BuildTransferError.limit }
        var categories = Set<String>()
        for entry in entries {
            guard identifier(entry.category, category: true) else { throw BuildTransferError.malformed }
            guard categories.insert(entry.category).inserted else { throw BuildTransferError.duplicate }
            if let quantity = entry.fields["quantity"], quantity != .number(1) { throw BuildTransferError.duplicate }
            if let slot = entry.fields["slot"], slot != .string("primary") { throw BuildTransferError.unsupported }
            if let required = entry.fields["requiredFeatures"], required != .array([]) { throw BuildTransferError.unsupported }
            guard let productValue = entry.fields["product"] else { throw BuildTransferError.malformed }
            // A null product is an explicitly empty slot. Every other product value
            // must expose a valid namespace and ID; a name hint alone is never a selection.
            if productValue != .null {
                guard let namespace = entry.namespace, identifier(namespace, category: true),
                      let id = entry.productID, identifier(id, category: false) else { throw BuildTransferError.malformed }
            }
            if let hint = entry.fields["nameHint"], hint.string == nil { throw BuildTransferError.malformed }
        }
    }

    // Accept only bounded characters allowed by the wire format; category and product identifiers have
    // distinct rules.
    static func identifier(_ text: String, category: Bool) -> Bool {
        let allowed = category ? "abcdefghijklmnopqrstuvwxyz0123456789.-" :
            "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._+-"
        return !text.isEmpty && text.utf8.count <= 128 && text.allSatisfy { allowed.contains($0) }
            && text.first.map { $0.isASCII && $0.isLetter || $0.isASCII && $0.isNumber } == true
    }

    // Reject empty, oversized, or control-character names before they can enter a transferred build.
    static func validName(_ name: String) -> Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && name.count <= 512 && name.utf8.count <= 4_096
            && !name.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) }
    }

    // Map only references in this app's catalog namespace into editable selections; keep other fields as
    // retained data.
    /// Maps only this catalog's identifiers into editable selections; foreign references remain retained data.
    static func configuration(from document: PortableBuild) -> BuildConfiguration {
        // Start with no local selections; only recognized category and namespace references may fill them.
        var configuration = BuildConfiguration()
        for entry in document.retention.entries {
            if let kind = PartKind.transferKind(entry.category),
               entry.namespace == PortableBuild.catalogNamespace, let id = entry.productID {
                configuration[kind] = id
            }
        }
        // Attach after mapping so assignments cannot erase retained entry fields.
        // Attach opaque extensions after assigning known selections, because selection setters can clear
        // superseded entry metadata.
        configuration.transferRetention = document.retention
        return configuration
    }

    // Update fields owned by this version inside retained entries, then encode and read back the bounded
    // export.
    static func data(configuration: BuildConfiguration, title: String, sourceVersion: String, date: Date,
                     names: [String: String] = [:]) throws -> Data {
        guard validName(title) else { throw BuildTransferError.malformed }
        var root = configuration.transferRetention?.rootFields ?? [:]
        var entries = configuration.transferRetention?.entries ?? []
        for kind in PartKind.allCases {
            let id = configuration[kind]
            // Locate the retained entry for this category so edits can update known fields without dropping
            // unrelated optional keys.
            let index = entries.firstIndex { $0.category == kind.transferID }
            // Foreign references stay read-only until the user explicitly changes this category.
            if let index, entries[index].namespace != nil,
               entries[index].namespace != PortableBuild.catalogNamespace, id.isEmpty { continue }
            // Start from the original entry and update only fields this version owns.
            // Rebuilding it from scratch would silently strip optional future extensions.
            var fields = index.map { entries[$0].fields } ?? [:]
            fields["category"] = .string(kind.transferID)
            if id.isEmpty { fields["product"] = .null; fields.removeValue(forKey: "nameHint") }
            else {
                if fields["product"]?.object?["id"]?.string != id {
                    fields.removeValue(forKey: "nameHint")
                }
                var product = fields["product"]?.object ?? [:]
                product["namespace"] = .string(PortableBuild.catalogNamespace)
                product["id"] = .string(id)
                // Replace the supported product reference inside its retained entry rather than rebuilding
                // the entire optional payload.
                fields["product"] = .object(product)
                if let name = names[id] { fields["nameHint"] = .string(name) }
            }
            let entry = PortableComponent(fields: fields)
            if let index { entries[index] = entry } else { entries.append(entry) }
        }
        root["format"] = .string(PortableBuild.format)
        root["version"] = .number(1)
        root["sourceAppVersion"] = .string(sourceVersion)
        root["exportedAt"] = .string(ISO8601DateFormatter().string(from: date))
        root["name"] = .string(title)
        root["requiredFeatures"] = .array([])
        root["components"] = .array(entries.map { .object($0.fields) })
        let encoder = JSONEncoder()
        // Stable key ordering makes exported files easier to inspect and compare.
        // It changes presentation of JSON, not which retained fields are included.
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(TransferJSON.object(root))
        _ = try decode(data) // The app never exports something its own bounded reader rejects.
        return data
    }

    // Measure opaque extension data separately, reserving space so known editable fields can still be
    // exported later.
    /// Budgets unknown metadata separately so later edits to known components can still be exported.
    static func validateRetention(_ retention: TransferRetention, reservingExportRoom: Bool = false) throws {
        try validate(retention.entries)
        guard !retention.rootFields.keys.contains(where: reserved.contains) else { throw BuildTransferError.malformed }
        let encoder = JSONEncoder()
        // Budget opaque content separately from the six bounded known controls.
        // Adding a selected known product/name must not exhaust its own import budget.
        var optionalEntries = retention.entries.map { entry -> TransferJSON in
            // An unsupported category is entirely opaque and counts in full. For known
            // categories below, remove only the bounded fields this app can regenerate.
            guard PartKind.transferKind(entry.category) != nil else { return .object(entry.fields) }
            var fields = entry.fields
            fields.removeValue(forKey: "category")
            fields.removeValue(forKey: "nameHint")
            if var product = fields["product"]?.object {
                product.removeValue(forKey: "namespace")
                product.removeValue(forKey: "id")
                if product.isEmpty { fields.removeValue(forKey: "product") }
                else { fields["product"] = .object(product) }
            } else { fields.removeValue(forKey: "product") }
            return .object(fields)
        }
        // Missing known categories still occupy their eventual empty-extension
        // position, keeping this budget stable as the user adds selections.
        let knownCount = retention.entries.filter { PartKind.transferKind($0.category) != nil }.count
        // Reserve placeholders for absent supported categories, keeping the opaque-data budget stable as
        // selections are added.
        let missingKnownCount = PartKind.allCases.count - knownCount
        optionalEntries += Array(repeating: .object([:]), count: missingKnownCount)
        let opaque = TransferJSON.object(["root": .object(retention.rootFields), "entries": .array(optionalEntries)])
        let opaqueData = try encoder.encode(opaque)
        // Earlier local writers did not budget missing-category placeholders.
        // Admit their at-most-three encoded bytes per placeholder on local reads
        // only; newly transferred content uses the canonical budget.
        // Allow the older local placeholder-accounting difference only on local reads, not on newly
        // transferred exports.
        let localLegacyAllowance = reservingExportRoom ? 0 : missingKnownCount * 3
        guard opaqueData.count <= maximumRetentionBytes + localLegacyAllowance else { throw BuildTransferError.limit }
        if reservingExportRoom {
            // Reserve more than the root controls and six selected references/hints
            // can add. Count opaque values so editing known fields cannot use this
            // allowance twice. Local reads keep accepting earlier retained records.
            var opaqueGuard = try TransferJSONGuard(data: opaqueData, maximumNodes: 8_064)
            try opaqueGuard.validate()
        }
        var guarder = try TransferJSONGuard(data: encoder.encode(retention))
        try guarder.validate()
    }
}
