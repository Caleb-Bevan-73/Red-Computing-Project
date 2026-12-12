// Loads the generated build catalog without making UI or persistence own product data.
// Decode the bundled catalog supplement and join it to the original selections.
// The comparison link and build-part identity are separate so saved IDs remain stable.

import Foundation

/// Internal bundled-data format, independent of the workspace and .redbuild schemas.
/// Rebuild with Tools/BuildCatalog/build_catalog.py when either comparison snapshot changes.
struct BuildCatalogSupplement: Decodable {
    let version: Int
    let legacyLinks: [String: String]
    let products: [Product]
    let excludedCPU: [String: String]
    let excludedGPU: [String: String]
    let sourceHashes: [String: String]

    struct Product: Decodable {
        // Identifies this value within its owning collection or stored snapshot.
        let id: String
        // Readable name kept separately from the identifier used to resolve this record.
        let name: String
        // Typed category that selects the applicable component or presentation path.
        let kind: PartKind
        // Additional readable context shown with the primary product or record name.
        let detail: String
        // Catalog-provided technology description; it is not inferred from a benchmark score.
        let technology: String
        // Resource reference supplied by the model rather than a URL guessed by a view.
        let resource: String
        // Optional cross-reference into comparison data, separate from the build catalog identity.
        let comparisonID: String?
        let quickChoice: Bool?
        let cpu: CPUSpecifications?
        let gpu: GPUSpecifications?
        let motherboard: MotherboardSpecifications?
        let ram: MemorySpecifications?
        let storage: StorageSpecifications?
        let psu: PowerSupplySpecifications?

        // Translate one decoded product record into the typed Part used by editing and compatibility
        // checks.
        func part() throws -> Part {
            let candidates: [ComponentSpecifications?] = [
                cpu.map(ComponentSpecifications.cpu), gpu.map(ComponentSpecifications.gpu),
                motherboard.map(ComponentSpecifications.motherboard), ram.map(ComponentSpecifications.ram),
                storage.map(ComponentSpecifications.storage), psu.map(ComponentSpecifications.psu)
            ]
            guard candidates.compactMap({ $0 }).count == 1 else { throw CatalogError.invalidData }
            let specifications: ComponentSpecifications
            switch kind {
            case .cpu: guard let cpu else { throw CatalogError.invalidData }; specifications = .cpu(cpu)
            case .gpu: guard let gpu else { throw CatalogError.invalidData }; specifications = .gpu(gpu)
            case .motherboard:
                guard let motherboard else { throw CatalogError.invalidData }; specifications = .motherboard(motherboard)
            case .ram: guard let ram else { throw CatalogError.invalidData }; specifications = .ram(ram)
            case .storage: guard let storage else { throw CatalogError.invalidData }; specifications = .storage(storage)
            case .psu: guard let psu else { throw CatalogError.invalidData }; specifications = .psu(psu)
            }
            guard BuildTransferCodec.identifier(id, category: false), !name.isEmpty,
                  let url = URL(string: resource), url.scheme == "https", url.host != nil else {
                throw CatalogError.invalidData
            }
            return Part(id: id, name: name, kind: kind, detail: detail, technology: technology,
                        resource: resource, specifications: specifications, comparisonID: comparisonID,
                        isQuickChoice: quickChoice == true)
        }
    }

    enum CatalogError: Error { case missingResource, invalidData }

    static let bundled: Result<BuildCatalogSupplement, Error> = Result { try load() }

    // Locate the bundled supplement and decode it locally; no catalog request is sent to a server.
    static func load(bundle: Bundle = .main) throws -> Self {
        guard let url = bundle.url(forResource: "BuildCatalogSupplement", withExtension: "json") else {
            throw CatalogError.missingResource
        }
        return try decode(Data(contentsOf: url))
    }

    // Check the supplement schema and product identities before it can extend the original catalog.
    static func decode(_ data: Data) throws -> Self {
        let snapshot = try JSONDecoder().decode(Self.self, from: data)
        guard snapshot.version == 1, !snapshot.products.isEmpty,
              Set(snapshot.products.map(\.id)).count == snapshot.products.count,
              Set(snapshot.legacyLinks.values).count == snapshot.legacyLinks.count else {
            throw CatalogError.invalidData
        }
        _ = try snapshot.products.map { try $0.part() }
        return snapshot
    }

    // Join validated supplemental parts to legacy choices while preserving the original selection
    // identities.
    func extending(_ original: [Part]) throws -> [Part] {
        guard Set(legacyLinks.keys).isSubset(of: Set(original.map(\.id))) else {
            throw CatalogError.invalidData
        }
        let original = original.map { part in
            var linked = part
            linked.comparisonID = legacyLinks[part.id]
            linked.isQuickChoice = true
            return linked
        }
        let result = original + (try products.map { try $0.part() })
        guard Set(result.map(\.id)).count == result.count else { throw CatalogError.invalidData }
        for kind in [PartKind.cpu, .gpu] {
            let ids = result.filter { $0.kind == kind }.compactMap(\.comparisonID)
            guard Set(ids).count == ids.count else { throw CatalogError.invalidData }
        }
        return result
    }
}
