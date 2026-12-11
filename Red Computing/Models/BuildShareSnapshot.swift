// Captures a fixed export preview; later edits to the live build cannot change this snapshot.

import Foundation

struct BuildShareRow: Identifiable {
    let id: String
    let title: String
    let selection: String
    let resource: URL?
    let unverified: Bool
}

/// Values captured at preview creation; no live editor reference is retained.
struct BuildShareSnapshot {
    let configuration: BuildConfiguration
    let title: String
    let generatedAt: Date
    let sourceVersion: String
    let rows: [BuildShareRow]
    let outstandingChecks: [String]
    let retainedDetails: String?
    // Sharing requires a real local or retained product reference. Named workspace
    // snapshots may still be empty; that separate editing policy does not relax the transfer format.
    var hasSelections: Bool {
        PartKind.allCases.contains { !configuration[$0].isEmpty }
            || configuration.transferRetention?.entries.contains(where: \.hasSelection) == true
    }

    init(configuration: BuildConfiguration, title: String, catalog: [Part], date: Date = .now,
         sourceVersion: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0") {
        self.configuration = configuration
        self.title = title
        generatedAt = date
        self.sourceVersion = sourceVersion
        let retained = configuration.transferRetention?.entries ?? []
        rows = PartKind.allCases.map { kind in
            let id = configuration[kind]
            let entry = retained.first { $0.category == kind.transferID }
            let part = catalog.first { $0.kind == kind && $0.id == id }
            let text: String
            // Resolve names from this app's catalog first. Sender hints are only a
            // fallback for unresolved references and must stay visibly unverified.
            if let part { text = part.name }
            else if !id.isEmpty {
                if let hint = entry?.hint {
                    text = String(localized: "Unavailable component: \(id) · Sender hint (unverified): \(hint)")
                } else { text = String(localized: "Unavailable component: \(id)") }
            }
            else if let entry, entry.hasSelection {
                text = String(localized: "Unavailable reference: \(entry.namespace ?? "") / \(entry.productID ?? "") · Sender hint (unverified): \(entry.hint ?? "—")")
            } else { text = String(localized: "Not selected") }
            let resource = part.flatMap { URL(string: $0.resource) }
            return BuildShareRow(id: kind.transferID, title: kind.title,
                                 selection: text, resource: resource?.scheme == "https" ? resource : nil,
                                 unverified: part == nil && (!id.isEmpty || entry?.hasSelection == true))
        } + retained.filter { PartKind.transferKind($0.category) == nil }.map { entry in
            BuildShareRow(id: entry.category, title: String(localized: "Unsupported category: \(entry.category)"),
                          selection: String(localized: "Unverified, read-only: \(entry.namespace ?? "—") / \(entry.productID ?? "—") · Sender hint: \(entry.hint ?? "—")"),
                          resource: nil, unverified: true)
        }
        // Evaluate the captured configuration now, so the preview's warnings
        // cannot drift if the user later changes the live editor.
        outstandingChecks = BuildCompatibility.evaluate(configuration, catalog: catalog)
            .filter { $0.status != .compatible }
            .map { "\($0.status.localizedTitle): \($0.message)" }
            + (rows.contains(where: \.unverified) ? [String(localized: "Unavailable and unsupported entries are unverified. Sender metadata is not trusted product information.")] : [])
        if let retention = configuration.transferRetention,
           let data = try? JSONEncoder().encode(retention) {
            retainedDetails = String(data: data, encoding: .utf8)
        } else { retainedDetails = nil }
    }

    func summary(title: String, includeLinks: Bool) -> String {
        var lines = [title, String(localized: "Shared from Red Computing"), ""]
        for row in rows {
            lines.append("\(row.title): \(row.selection)")
            if includeLinks, let url = row.resource { lines.append(url.absoluteString) }
        }
        lines += ["", String(localized: "Outstanding compatibility checks"), outstandingChecks.joined(separator: "\n"),
                  "", String(localized: "This is not a fully verified PC. Confirm exact manuals, physical fit and cooling before ordering."),
                  String(localized: "Generated at \(generatedAt.formatted(date: .abbreviated, time: .shortened)). This is the export time, not a specification-verification date.")]
        return lines.joined(separator: "\n")
    }
}
