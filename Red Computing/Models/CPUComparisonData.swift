// Typed CPU catalog and study records loaded from a validated, read-only SQLite snapshot.
// Load and validate CPU catalog, study, and measurement records from the bundled database.
// Product identity and study evidence stay separate, and estimates retain their provenance.

import Foundation
import SQLite3

nonisolated enum CPUWorkload: String, Codable, CaseIterable, Identifiable, Sendable {
    case gaming, compute
    // Identifies this value within its owning collection or stored snapshot.
    var id: Self { self }
    // Text used as the visible title or control label for this value.
    var title: LocalizedStringResource {
        switch self {
        case .gaming: "Gaming"
        case .compute: "Raw compute"
        }
    }
}

nonisolated struct CPURecord: Codable, Identifiable, Sendable {
    // Identifies this value within its owning collection or stored snapshot.
    let id: String
    // Readable name kept separately from the identifier used to resolve this record.
    let name: String
    // Source catalog vendor name used for grouping and filtering.
    let vendor: String
    // Source catalog family label used for grouping and readable context.
    let family: String
    // Category used to group this record and apply the appropriate presentation or matching rules.
    let category: String
    // Release-year value from the snapshot, rather than a date inferred at runtime.
    let year: Int
    // Original readable release-date detail retained alongside structured fields.
    let releaseText: String
    // Documented processor core count; optional absence is not treated as zero.
    let cores: Int?
    // Documented hardware thread count, distinct from the number of physical cores.
    let threads: Int?
    // Published base frequency in gigahertz when the record supplies it.
    let baseGHz: Double?
    // Published boost frequency in gigahertz when the record supplies it.
    let boostGHz: Double?
    // Documented CPU socket used by compatibility matching.
    let socket: String?
    let memory: String?
    let power: String?
    let cache: String?
    // Citation or source destination retained with the record; reading a local value does not fetch it.
    let sourceURL: String
    let sourceRevision: String?

    // Require matching configuration evidence before treating two records as compatible interpolation
    // inputs.
    /// Defines which recorded CPU configurations may share interpolation anchors; it does not establish equal real-world performance.
    func matchesInterpolationConfiguration(of other: CPURecord) -> Bool {
        // Missing core/thread/cache evidence disqualifies a peer. Unknown data must
        // not make two processors look like a valid matching configuration.
        guard let cores, let threads, let cache, !cache.isEmpty,
              let otherCache = other.cache else { return false }
        // Normalize comparison text for matching; the source labels remain available for display.
        // Ignore source formatting differences in cache text, while retaining the
        // actual specification. X3D and standard variants remain separate in the comparison below.
        func normalized(_ value: String) -> String {
            value.components(separatedBy: .whitespacesAndNewlines).joined().lowercased()
        }
        return vendor == other.vendor && family == other.family && category == other.category
            && cores == other.cores && threads == other.threads
            && normalized(cache) == normalized(otherCache)
            && name.uppercased().contains("X3D") == other.name.uppercased().contains("X3D")
    }

    // Additional readable context shown with the primary product or record name.
    var detail: String {
        [vendor.uppercased(), String(year), category, family].joined(separator: " · ")
    }
}

nonisolated struct CPUStudy: Codable, Identifiable, Sendable {
    // Identifies this value within its owning collection or stored snapshot.
    let id: String
    let mode: CPUWorkload
    // Text used as the visible title or control label for this value.
    let title: String
    // Unit that explains how the associated numeric values should be read.
    let unit: String
    // Citation or source destination retained with the record; reading a local value does not fetch it.
    let sourceURL: String
    // Study context and limitations retained with this snapshot.
    let notes: String
    // Date identifying the bundled study snapshot rather than the current date.
    let snapshotDate: String
    // Typed category that selects the applicable component or presentation path.
    let kind: String

    // Expose the study's supported interpolation coordinate rather than deriving an arbitrary performance
    // multiplier.
    func interpolationCoordinate(for cpu: CPURecord) -> Double? {
        // Use the same coordinate as the offline importer: base clock for multi-thread
        // studies, boost clock otherwise. This is a heuristic coordinate, not a universal speed rating.
        kind == "multi" ? cpu.baseGHz : cpu.boostGHz
    }
}

nonisolated struct CPUMeasurement: Codable, Identifiable, Sendable {
    // Identifies this value within its owning collection or stored snapshot.
    let id: String
    // Reference used to resolve a CPU from the relevant catalog.
    let cpuID: String
    // Stable reference to the study whose evidence is currently being interpreted.
    let studyID: String
    let value: Double
    // Distinguishes a labeled estimate from evidence classified as measured input.
    let estimated: Bool
    let method: String
    // Anchor IDs identify measurement rows, not CPU rows. Estimate validation can
    // therefore verify their study, measured status, hardware configuration, and score.
    let anchorLowID: String?
    // Upper evidence anchor used by this estimate, retained for provenance.
    let anchorHighID: String?
}

nonisolated struct CPUComparisonPoint: Identifiable, Sendable {
    let cpu: CPURecord
    let measurement: CPUMeasurement
    // Identifies this value within its owning collection or stored snapshot.
    var id: String { measurement.id }
}

nonisolated struct CPUComparisonDataset: Sendable {
    let catalog: [CPURecord]
    let studies: [CPUStudy]
    let measurements: [CPUMeasurement]

    enum DataError: LocalizedError {
        case missingResource, invalidData
        var errorDescription: String? {
            switch self {
            case .missingResource: "The bundled CPU database is unavailable."
            case .invalidData: "The CPU database contains invalid catalog, study, or estimate records."
            }
        }
    }

    // Return validated bundled CPU data, reading the local snapshot when the loading path requires it.
    static func load(bundle: Bundle = .main) throws -> Self {
        guard let url = bundle.url(forResource: "CPUData", withExtension: "sqlite") else { throw DataError.missingResource }
        return try load(databaseURL: url)
    }

    // Return validated bundled CPU data, reading the local snapshot when the loading path requires it.
    static func load(databaseURL: URL) throws -> Self {
        var db: OpaquePointer?
        guard sqlite3_open_v2(databaseURL.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            sqlite3_close(db)
            throw DataError.invalidData
        }
        defer { sqlite3_close(db) }
        // Read each SQLite result through a typed decoding path, keeping database handling out of view
        // layout.
        func rows<T: Decodable>(_ type: T.Type, sql: String) throws -> T {
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { throw DataError.invalidData }
            // Release each prepared statement before leaving this nested reader, including
            // on throws; the outer defer then closes the database after all table reads finish.
            defer { sqlite3_finalize(statement) }
            var records: [[String: Any]] = []
            var status = sqlite3_step(statement)
            while status == SQLITE_ROW {
                var record: [String: Any] = [:]
                for column in 0..<sqlite3_column_count(statement) {
                    let key = String(cString: sqlite3_column_name(statement, column))
                    switch sqlite3_column_type(statement, column) {
                    case SQLITE_INTEGER:
                        let value = sqlite3_column_int64(statement, column)
                        // SQLite stores the flag as an integer; the Codable model expects a Boolean.
                        // Keep ordinary integer columns numeric when forming the intermediate JSON records.
                        if key == "estimated" { record[key] = value != 0 } else { record[key] = value }
                    case SQLITE_FLOAT: record[key] = sqlite3_column_double(statement, column)
                    case SQLITE_TEXT:
                        if let value = sqlite3_column_text(statement, column) { record[key] = String(cString: value) }
                    default: break // SQL NULL remains unknown, never zero.
                    }
                }
                records.append(record)
                status = sqlite3_step(statement)
            }
            // Finishing the row loop is not itself success: a query error can also end it.
            // Require DONE so a partial table cannot be published as a complete dataset.
            guard status == SQLITE_DONE else { throw DataError.invalidData }
            return try JSONDecoder().decode(type, from: JSONSerialization.data(withJSONObject: records))
        }
        struct Version: Decodable { let user_version: Int }
        let version = try rows([Version].self, sql: "PRAGMA user_version")
        // This is the CPU database schema version, independent of app and GPU schema
        // versions. Reject an unexpected layout before attempting to decode its tables.
        guard version.first?.user_version == 1 else { throw DataError.invalidData }
        let result = try Self(
            catalog: rows([CPURecord].self, sql: "SELECT * FROM cpu ORDER BY vendor, year, name, id"),
            studies: rows([CPUStudy].self, sql: "SELECT * FROM study ORDER BY rowid"),
            measurements: rows([CPUMeasurement].self, sql: "SELECT * FROM measurement ORDER BY rowid"))
        try result.validate()
        return result
    }

    // Reject inconsistent identities, invalid measurement values, and unsupported evidence relationships at
    // the data boundary.
    func validate() throws {
        guard !catalog.isEmpty, !studies.isEmpty,
              Set(catalog.map(\.id)).count == catalog.count,
              Set(studies.map(\.id)).count == studies.count,
              Set(measurements.map(\.id)).count == measurements.count else { throw DataError.invalidData }
        // Check uniqueness above before constructing dictionaries that require it.
        // Subsequent lookups may then resolve one unambiguous CPU or measurement per ID.
        let cpus = Dictionary(uniqueKeysWithValues: catalog.map { ($0.id, $0) })
        let studyIDs = Set(studies.map(\.id))
        let results = Dictionary(uniqueKeysWithValues: measurements.map { ($0.id, $0) })
        var pairs: Set<String> = []
        for study in studies {
            guard !study.id.isEmpty, !study.id.contains("/"), study.unit == "Index",
                  study.mode == .gaming ? study.kind == "gaming" : ["single", "multi"].contains(study.kind) else {
                throw DataError.invalidData
            }
        }
        for cpu in catalog {
            guard ["amd", "intel"].contains(cpu.vendor), (2008...2026).contains(cpu.year),
                  ["desktop", "laptop", "workstation"].contains(cpu.category),
                  !cpu.id.isEmpty, !cpu.id.contains("/"), !cpu.name.isEmpty,
                  cpu.cores.map({ $0 > 0 }) ?? true, cpu.threads.map({ $0 > 0 }) ?? true,
                  cpu.baseGHz.map({ $0.isFinite && $0 > 0 }) ?? true,
                  cpu.boostGHz.map({ $0.isFinite && $0 > 0 }) ?? true else { throw DataError.invalidData }
        }
        for measurement in measurements {
            guard let cpu = cpus[measurement.cpuID], studyIDs.contains(measurement.studyID),
                  measurement.value.isFinite, measurement.value > 0,
                  // Composite keys also enforce one score per CPU per study, independently of
                  // the measurement's own ID. Slash-free source IDs make this separator unambiguous.
                  pairs.insert(measurement.studyID + "/" + measurement.cpuID).inserted else { throw DataError.invalidData }
            // An estimated flag is a provenance contract, not just a chart symbol.
            // Both anchors must resolve to measured inputs in this exact study and hardware group.
            if measurement.estimated {
                guard !measurement.method.isEmpty,
                      let lowID = measurement.anchorLowID, let highID = measurement.anchorHighID,
                      lowID != highID, let low = results[lowID], let high = results[highID],
                      !low.estimated, !high.estimated,
                      low.studyID == measurement.studyID, high.studyID == measurement.studyID,
                      let lowCPU = cpus[low.cpuID], let highCPU = cpus[high.cpuID],
                      lowCPU.matchesInterpolationConfiguration(of: cpu),
                      highCPU.matchesInterpolationConfiguration(of: cpu),
                      let study = studies.first(where: { $0.id == measurement.studyID }),
                      let x = study.interpolationCoordinate(for: cpu),
                      let a = study.interpolationCoordinate(for: lowCPU),
                      let b = study.interpolationCoordinate(for: highCPU),
                      a < x, x < b, low.value <= high.value,
                      low.value <= measurement.value, measurement.value <= high.value else { throw DataError.invalidData }
                // The strict bounds above put x inside (a, b), so the fraction is between 0
                // and 1 and its denominator is positive. Recompute the interpolated score independently.
                let expected = low.value + (high.value - low.value) * (x - a) / (b - a)
                // The importer rounds estimates to two decimal places. Allow half a cent of
                // rounding plus a small floating-point margin, not arbitrary drift from the formula.
                guard abs(expected - measurement.value) <= 0.00501 else { throw DataError.invalidData }
                // Ambiguous ties and nearer measured peers invalidate these anchors.
                let coordinates = measurements.compactMap { peer -> Double? in
                    guard !peer.estimated, peer.studyID == study.id,
                          let peerCPU = cpus[peer.cpuID],
                          peerCPU.matchesInterpolationConfiguration(of: cpu) else { return nil }
                    return study.interpolationCoordinate(for: peerCPU)
                }
                // A measured peer at x makes this one-dimensional estimate ambiguous. Each
                // bound must also be unique, with no closer measured peer skipped on either side.
                guard !coordinates.contains(x),
                      coordinates.filter({ $0 == a }).count == 1,
                      coordinates.filter({ $0 == b }).count == 1,
                      !coordinates.contains(where: { ($0 > a && $0 < x) || ($0 > x && $0 < b) }) else {
                    throw DataError.invalidData
                }
            // Measured inputs must not carry estimation anchors. Keep their provenance
            // distinct from derived rows even when a measured score happens to match an estimate.
            } else if measurement.anchorLowID != nil || measurement.anchorHighID != nil {
                throw DataError.invalidData
            }
        }
    }
}

/// One cached immutable import; SQLite parsing stays off the main actor.
actor CPUDataStore {
    static let shared = CPUDataStore()
    private var cached: CPUComparisonDataset?

    // Return validated bundled CPU data, reading the local snapshot when the loading path requires it.
    func load() throws -> CPUComparisonDataset {
        if let cached { return cached }
        let data = try CPUComparisonDataset.load()
        // Cache only a fully loaded and validated dataset. A thrown load leaves the
        // cache empty so a later retry can attempt the read again.
        cached = data
        return data
    }
}

nonisolated enum CPUDataNotice {
    static let text: String = {
        guard let url = Bundle.main.url(forResource: "CPUDataNotice", withExtension: "txt"),
              let notice = try? String(contentsOf: url, encoding: .utf8) else {
            return "The CPU data source notice is unavailable."
        }
        return notice
    }()
}
