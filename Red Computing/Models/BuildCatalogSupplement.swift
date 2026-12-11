// Loads the generated build catalog without making UI or persistence own product data.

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
        let id: String
        let name: String
        let kind: PartKind
        let detail: String
        let technology: String
        let resource: String
        let comparisonID: String?
        let quickChoice: Bool?
        let cpu: CPUSpecifications?
        let gpu: GPUSpecifications?
        let motherboard: MotherboardSpecifications?
        let ram: MemorySpecifications?
        let storage: StorageSpecifications?
        let psu: PowerSupplySpecifications?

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

    static func load(bundle: Bundle = .main) throws -> Self {
        guard let url = bundle.url(forResource: "BuildCatalogSupplement", withExtension: "json") else {
            throw CatalogError.missingResource
        }
        return try decode(Data(contentsOf: url))
    }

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
