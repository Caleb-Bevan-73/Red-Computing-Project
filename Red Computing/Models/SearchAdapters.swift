// Chooses approved search fields for each model, without inventing missing hardware information.
// Select the approved searchable fields for products, articles, GPUs, and saved builds.
// Prepared records retain their original item so matches can return the exact domain value.

import Foundation

struct SavedBuildSearchRow: Identifiable {
    let build: SavedBuild
    let selectionSummary: String
    // Identifies this value within its owning collection or stored snapshot.
    var id: UUID { build.id }
}

/// Approved fields only: no inferred brands, aliases, URLs or compatibility prose.
enum SearchAdapters {
    // Prepare searchable catalog fields while preserving the original Part as the returned match value.
    static func component(_ part: Part, locale: Locale) -> SearchRecord<Part> {
        SearchRecord(part, primary: [part.name, part.id],
            fields: [part.kind.title, part.kind.transferID, part.detail, part.technology] + descriptors(part.specifications),
            locale: locale)
    }

    // Prepare article identity, title, category, and reading fields for local educational search.
    static func article(_ article: GuideArticle, locale: Locale) -> SearchRecord<GuideArticle> {
        SearchRecord(article, primary: [article.title],
            fields: [article.category, article.summary, article.body], locale: locale)
    }

    // Prepare the GPU's approved catalog descriptors for search independently of chart measurements.
    static func gpu(_ gpu: GPURecord, locale: Locale) -> SearchRecord<GPURecord> {
        SearchRecord(gpu, primary: [gpu.name, gpu.id],
                     fields: [gpu.architecture, gpu.detail], locale: locale)
    }

    // Prepare a named build and its readable selections without making retained foreign fields into local
    // products.
    static func savedBuild(_ build: SavedBuild, catalog: [PartKind: [String: Part]], locale: Locale) -> SearchRecord<SavedBuildSearchRow> {
        var fields: [String] = []
        var descriptions: [String] = []
        let retained = build.configuration.transferRetention?.entries ?? []
        // Use the saved configuration's IDs, not the mutable editor. Missing catalog
        // entries still contribute their explicit IDs and remain visible as unavailable.
        for kind in PartKind.allCases {
            let id = build.configuration[kind]
            if !id.isEmpty {
                fields += [kind.title, kind.transferID, id]
                if let part = catalog[kind]?[id] {
                    fields.append(part.name)
                    descriptions.append(part.name)
                } else {
                    descriptions.append(String(localized: "Unavailable component: \(id)"))
                }
            }
        }
        for entry in retained where entry.hasSelection {
            let kind = PartKind.transferKind(entry.category)
            // A resolved/local ordinary selection is authoritative over retained hints.
            if let kind, !build.configuration[kind].isEmpty { continue }
            fields += [entry.category, entry.namespace ?? "", entry.productID ?? "", entry.hint ?? ""]
            descriptions.append(String(localized: "Unverified \(entry.category): \(entry.namespace ?? "") / \(entry.productID ?? "") · Sender hint: \(entry.hint ?? "—")"))
        }
        let summary = descriptions.isEmpty ? String(localized: "No components selected.") : descriptions.joined(separator: " · ")
        // Only the saved build's name is a primary relevance field. Component matches
        // remain searchable secondary fields and the summary explains which snapshot matched.
        return SearchRecord(SavedBuildSearchRow(build: build, selectionSummary: summary),
                            primary: [build.name], fields: fields, locale: locale)
    }

    // Prepare ID lookups so saved-build summaries do not repeatedly scan every expanded catalog record.
    static func catalogLookup(_ catalog: [Part]) -> [PartKind: [String: Part]] {
        var result: [PartKind: [String: Part]] = [:]
        // Resolve names within their component category as well as ID; identical
        // identifier text in another category must not supply the displayed part.
        for part in catalog { result[part.kind, default: [:]][part.id] = part }
        return result
    }

    // Collect the selected category's readable descriptors while retaining unavailable-selection context.
    private static func descriptors(_ specs: ComponentSpecifications) -> [String] {
        switch specs {
        case .unknown, .gpu, .psu: []
        case .cpu(let value): [value.socket, value.memoryGeneration, value.powerBudgetNote].compactMap { $0 }
        case .motherboard(let value):
            [value.socket, value.chipset, value.memoryGeneration, value.memoryProfile, value.storageInterface,
             value.recommendedStorageSlot, value.installationNote, value.powerConnectionNote].compactMap { $0 } + value.storageFormFactors
        case .ram(let value): [value.generation, value.profile]
        case .storage(let value): [value.interface, value.formFactor]
        }
    }
}
