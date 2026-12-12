// Loads and validates bundled GPU records, studies, and measurements from read-only SQLite.
// Decode the bundled GPU comparison snapshot into typed catalog and study records.
// Measurements carry their workload context and estimate status alongside the numeric value.

import Foundation
import SQLite3

/// Groups consumer desktop, consumer laptop, and professional hardware for browsing.
enum GPUCategory: String, Codable, CaseIterable, Identifiable {
    case desktop, laptop, workstation
    // Identifies this value within its owning collection or stored snapshot.
    var id: String { rawValue }
    // Text used as the visible title or control label for this value.
    var title: String {
        switch self {
        case .desktop: "Desktop"
        case .laptop: "Laptop"
        case .workstation: "Workstation"
        }
    }
}

enum GPUWorkload: String, Codable, CaseIterable, Identifiable {
    case raster, enhanced, blender, cad, ai
    // Identifies this value within its owning collection or stored snapshot.
    var id: String { rawValue }
    // Text used as the visible title or control label for this value.
    var title: String {
        switch self {
        case .raster: "Raw raster"
        case .enhanced: "Upscaling + frame generation"
        case .blender: "Blender"
        case .cad: "CAD"
        case .ai: "Local AI"
        }
    }
}

/// Identifies a hardware variant independently of the tests that happen to include it.
struct GPURecord: Codable, Identifiable {
    // Identifies this value within its owning collection or stored snapshot.
    let id: String
    // Readable name kept separately from the identifier used to resolve this record.
    let name: String
    // Source catalog vendor name used for grouping and filtering.
    let vendor: String
    // Architecture grouping retained from the GPU catalog.
    let architecture: String
    // Category used to group this record and apply the appropriate presentation or matching rules.
    let category: GPUCategory
    // Whether the source identifies this GPU record as a mobile variant.
    let mobile: Bool
    // Release-year value from the snapshot, rather than a date inferred at runtime.
    let year: Int?
    // Documented graphics memory capacity, when the snapshot supplies it.
    let memoryGB: Double?
    // Source label for the graphics memory technology.
    let memoryType: String?
    // Source power value in watts when supplied; missing values remain absent.
    let powerW: Double?
    // Citation or source destination retained with the record; reading a local value does not fetch it.
    let sourceURL: String
    // Marks a family/aggregate record separately from a specific product variant.
    var aggregate: Bool? = nil

    // Additional readable context shown with the primary product or record name.
    var detail: String {
        var fields = [vendor.uppercased(), architecture]
        if let year { fields.append(String(year)) }
        if let memoryGB { fields.append("\(memoryGB.formatted()) GB") }
        if mobile && category == .workstation { fields.append("Mobile workstation") }
        else { fields.append(category.title) }
        return fields.joined(separator: " · ")
    }
}

/// Describes one test's units and conditions; scores from different studies are not interchangeable.
struct GPUStudy: Codable, Identifiable {
    // Identifies this value within its owning collection or stored snapshot.
    let id: String
    let mode: GPUWorkload
    // Text used as the visible title or control label for this value.
    let title: String
    // Unit that explains how the associated numeric values should be read.
    let unit: String
    // Citation or source destination retained with the record; reading a local value does not fetch it.
    let sourceURL: String
    // Study context and limitations retained with this snapshot.
    let notes: String
    let resolutions: [String]
    let configurations: [String]
    var displayTitle: String {
        title.replacingOccurrences(of: "Tom’s Hardware · ", with: "")
    }
    // Publication metadata supplied by the study snapshot.
    let published: String
}

/// Stores one result and its provenance, including whether it is an estimate.
struct GPUMeasurement: Codable, Identifiable {
    // Identifies this value within its owning collection or stored snapshot.
    let id: String
    // Reference used to resolve a GPU from the relevant catalog.
    let gpuID: String
    // Stable reference to the study whose evidence is currently being interpreted.
    let studyID: String
    let value: Double
    let resolution: String
    let configuration: String
    let context: String
    let low: Double?
    // Citation or source destination retained with the record; reading a local value does not fetch it.
    let sourceURL: String?
    // Distinguishes a labeled estimate from evidence classified as measured input.
    var estimated: Bool? = nil
    // Method label retained with an estimated GPU measurement.
    var estimateMethod: String? = nil
}

/// Joins a measurement to its hardware record for chart and ranking presentation.
struct GPUComparisonPoint: Identifiable {
    let gpu: GPURecord
    let measurement: GPUMeasurement
    // Identifies this value within its owning collection or stored snapshot.
    var id: String { measurement.id }
}

struct GPUComparisonDataset {
    let catalog: [GPURecord]
    let studies: [GPUStudy]
    let measurements: [GPUMeasurement]

    enum DataError: LocalizedError {
        case missingResource(String)
        case invalidData
        var errorDescription: String? {
            switch self {
            case .missingResource(let name): "Missing bundled GPU data: \(name)."
            case .invalidData: "GPU data contains invalid or ambiguous benchmark records."
            }
        }
    }

    static let bundled: Result<GPUComparisonDataset, Error> = Result {
        try load()
    }

    // Open the read-only comparison snapshot and resolve its typed catalog, studies, and measurements.
    static func load(bundle: Bundle = .main) throws -> GPUComparisonDataset {
        guard let url = bundle.url(forResource: "GPUData", withExtension: "sqlite") else {
            throw DataError.missingResource("GPUData.sqlite")
        }
        return try load(databaseURL: url)
    }

    // Open the read-only comparison snapshot and resolve its typed catalog, studies, and measurements.
    /// Opens the bundled schema read-only, reconstructs ordered study options, and validates relationships.
    static func load(databaseURL: URL) throws -> GPUComparisonDataset {
        var database: OpaquePointer?
        guard sqlite3_open_v2(databaseURL.path, &database, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            sqlite3_close(database)
            throw DataError.invalidData
        }
        defer { sqlite3_close(database) }
        // Walk SQLite rows and pass complete column values into the decoder rather than constructing
        // view-specific records.
        func rows(_ sql: String) throws -> [[String: Any]] {
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else {
                throw DataError.invalidData
            }
            // Finalize the prepared statement on success or throw, before the enclosing
            // database closes. Each step below advances this statement's row cursor.
            defer { sqlite3_finalize(statement) }
            var result: [[String: Any]] = []
            var status = sqlite3_step(statement)
            while status == SQLITE_ROW {
                var row: [String: Any] = [:]
                for column in 0..<sqlite3_column_count(statement) {
                    let name = String(cString: sqlite3_column_name(statement, column))
                    switch sqlite3_column_type(statement, column) {
                    case SQLITE_INTEGER:
                        let value = sqlite3_column_int64(statement, column)
                        // SQLite stores these flags as integers; Codable expects JSON booleans.
                        if name == "mobile" || name == "aggregate" || name == "estimated" { row[name] = value != 0 }
                        else { row[name] = value }
                    case SQLITE_FLOAT: row[name] = sqlite3_column_double(statement, column)
                    case SQLITE_TEXT:
                        if let text = sqlite3_column_text(statement, column) { row[name] = String(cString: text) }
                    // SQL NULL contributes no dictionary value, allowing optional Codable
                    // properties to stay nil instead of replacing unknown specifications with zero.
                    default: break
                    }
                }
                result.append(row)
                status = sqlite3_step(statement)
            }
            // No more rows is success only when SQLite reports DONE. An I/O or query
            // error must reject the load rather than return a plausible-looking partial catalog.
            guard status == SQLITE_DONE else { throw DataError.invalidData }
            return result
        }
        guard try rows("PRAGMA user_version").first?["user_version"] as? Int64 == 2 else {
            throw DataError.invalidData
        }
        let options = try rows("SELECT * FROM study_option ORDER BY ordinal")
        var studyRows = try rows("SELECT * FROM study ORDER BY rowid")
        for index in studyRows.indices {
            for kind in ["resolutions", "configurations"] {
                studyRows[index][kind] = options.filter {
                    $0["studyID"] as? String == studyRows[index]["id"] as? String && $0["kind"] as? String == kind
                }.compactMap { $0["value"] as? String }
            }
        }
        // Decode one typed record from its stored representation; malformed contents become an explicit
        // load failure.
        // Convert typed SQL columns into the existing Codable models; no JSON resource or blob is stored.
        func decode<T: Decodable>(_ type: T.Type, _ records: [[String: Any]]) throws -> T {
            try JSONDecoder().decode(type, from: JSONSerialization.data(withJSONObject: records))
        }
        let data = GPUComparisonDataset(
            catalog: try decode([GPURecord].self, rows("SELECT * FROM gpu ORDER BY rowid")),
            studies: try decode([GPUStudy].self, studyRows),
            measurements: try decode([GPUMeasurement].self, rows("SELECT * FROM measurement ORDER BY rowid")))
        try data.validate()
        return data
    }

    // Check the linked dataset before charts use it, keeping invalid values and broken references out of
    // presentation.
    /// Rejects duplicate IDs, dangling references, invalid scores, and unsupported test conditions.
    func validate() throws {
        let gpuIDs = Set(catalog.map(\.id))
        let studyIDs = Set(studies.map(\.id))
        guard gpuIDs.count == catalog.count,
              studyIDs.count == studies.count,
              Set(measurements.map(\.id)).count == measurements.count else {
            throw DataError.invalidData
        }
        // The uniqueness check above must run first: this initializer assumes unique
        // keys. The map then lets every measurement validate against its exact study.
        let studyMap = Dictionary(uniqueKeysWithValues: studies.map { ($0.id, $0) })
        for measurement in measurements {
            guard gpuIDs.contains(measurement.gpuID),
                  let study = studyMap[measurement.studyID],
                  measurement.value.isFinite, measurement.value > 0,
                  study.configurations.contains(measurement.configuration),
                  study.resolutions.isEmpty ? measurement.resolution.isEmpty : study.resolutions.contains(measurement.resolution),
                  measurement.low.map({ $0.isFinite && $0 >= 0 && $0 <= measurement.value }) ?? true else {
                throw DataError.invalidData
            }
        }
    }
}
