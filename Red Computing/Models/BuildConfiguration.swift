// Stores selected component IDs and preserves unfamiliar imported details until the user edits them.

import Foundation

nonisolated struct BuildConfiguration: Codable, Equatable, Sendable {
    var cpuID = ""
    var gpuID = ""
    var motherboardID = ""
    var ramID = ""
    var storageID = ""
    var psuID = ""
    var transferRetention: TransferRetention?

    subscript(kind: PartKind) -> String {
        get {
            switch kind {
            case .cpu: cpuID
            case .gpu: gpuID
            case .motherboard: motherboardID
            case .ram: ramID
            case .storage: storageID
            case .psu: psuID
            }
        }
        set {
            if let index = transferRetention?.entries.firstIndex(where: { $0.category == kind.transferID }) {
                // Optional metadata stays inert provenance even after an edit.
                // Only these ordinary IDs determine the editable selection.
                var fields = transferRetention?.entries[index].fields ?? [:]
                // A sender's display name may describe the old product. Drop that hint
                // when the user changes or removes this category, but retain unrelated extension fields.
                fields.removeValue(forKey: "nameHint")
                if newValue.isEmpty {
                    // An explicit JSON null records a cleared selection. Removing the whole
                    // entry would also lose metadata that this version does not understand.
                    fields["product"] = .null
                } else {
                    var product = fields["product"]?.object ?? [:]
                    product["namespace"] = .string(PortableBuild.catalogNamespace)
                    product["id"] = .string(newValue)
                    fields["product"] = .object(product)
                }
                transferRetention?.entries[index] = PortableComponent(fields: fields)
            }
            switch kind {
            case .cpu: cpuID = newValue
            case .gpu: gpuID = newValue
            case .motherboard: motherboardID = newValue
            case .ram: ramID = newValue
            case .storage: storageID = newValue
            case .psu: psuID = newValue
            }
        }
    }

    private enum CodingKeys: String, CodingKey {
        case cpuID, gpuID, motherboardID, ramID, storageID, psuID, transferRetention
    }

    init(cpuID: String = "", gpuID: String = "", motherboardID: String = "",
         ramID: String = "", storageID: String = "", psuID: String = "") {
        self.cpuID = cpuID
        self.gpuID = gpuID
        self.motherboardID = motherboardID
        self.ramID = ramID
        self.storageID = storageID
        self.psuID = psuID
    }

    // Version-one snapshots contain only CPU/GPU IDs. Missing selections stay unset.
    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        // Missing fields use the empty-selection default for older snapshots.
        // A present value of the wrong type still throws instead of silently discarding damaged data.
        cpuID = try values.decodeIfPresent(String.self, forKey: .cpuID) ?? ""
        gpuID = try values.decodeIfPresent(String.self, forKey: .gpuID) ?? ""
        motherboardID = try values.decodeIfPresent(String.self, forKey: .motherboardID) ?? ""
        ramID = try values.decodeIfPresent(String.self, forKey: .ramID) ?? ""
        storageID = try values.decodeIfPresent(String.self, forKey: .storageID) ?? ""
        psuID = try values.decodeIfPresent(String.self, forKey: .psuID) ?? ""
        transferRetention = try values.decodeIfPresent(TransferRetention.self, forKey: .transferRetention)
    }
}
