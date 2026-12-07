import Foundation
import SQLite3

enum GPUCategory: String, Codable, CaseIterable, Identifiable {
    case desktop, laptop, workstation
    var id: String { rawValue }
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
    var id: String { rawValue }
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

struct GPURecord: Codable, Identifiable {
    let id: String
    let name: String
    let vendor: String
    let architecture: String
    let category: GPUCategory
    let mobile: Bool
    let year: Int?
    let memoryGB: Double?
    let memoryType: String?
    let powerW: Double?
    let sourceURL: String
    var aggregate: Bool? = nil

    var detail: String {
        var fields = [vendor.uppercased(), architecture]
        if let year { fields.append(String(year)) }
        if let memoryGB { fields.append("\(memoryGB.formatted()) GB") }
        if mobile && category == .workstation { fields.append("Mobile workstation") }
        else { fields.append(category.title) }
        return fields.joined(separator: " · ")
    }
}

struct GPUStudy: Codable, Identifiable {
    let id: String
    let mode: GPUWorkload
    let title: String
    let unit: String
    let sourceURL: String
    let notes: String
    let resolutions: [String]
    let configurations: [String]
    var displayTitle: String {
        title.replacingOccurrences(of: "Tom’s Hardware · ", with: "")
    }
    let published: String
}

struct GPUMeasurement: Codable, Identifiable {
    let id: String
    let gpuID: String
    let studyID: String
    let value: Double
    let resolution: String
    let configuration: String
    let context: String
    let low: Double?
    let sourceURL: String?
    var estimated: Bool? = nil
    var estimateMethod: String? = nil
}

struct GPUComparisonPoint: Identifiable {
    let gpu: GPURecord
    let measurement: GPUMeasurement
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

    static func load(bundle: Bundle = .main) throws -> GPUComparisonDataset {
        guard let url = bundle.url(forResource: "GPUData", withExtension: "sqlite") else {
            throw DataError.missingResource("GPUData.sqlite")
        }
        return try load(databaseURL: url)
    }

    static func load(databaseURL: URL) throws -> GPUComparisonDataset {
        var database: OpaquePointer?
        guard sqlite3_open_v2(databaseURL.path, &database, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            sqlite3_close(database)
            throw DataError.invalidData
        }
        defer { sqlite3_close(database) }
        func rows(_ sql: String) throws -> [[String: Any]] {
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else {
                throw DataError.invalidData
            }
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
                        if name == "mobile" || name == "aggregate" || name == "estimated" { row[name] = value != 0 }
                        else { row[name] = value }
                    case SQLITE_FLOAT: row[name] = sqlite3_column_double(statement, column)
                    case SQLITE_TEXT:
                        if let text = sqlite3_column_text(statement, column) { row[name] = String(cString: text) }
                    default: break
                    }
                }
                result.append(row)
                status = sqlite3_step(statement)
            }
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

    func validate() throws {
        let gpuIDs = Set(catalog.map(\.id))
        let studyIDs = Set(studies.map(\.id))
        guard gpuIDs.count == catalog.count,
              studyIDs.count == studies.count,
              Set(measurements.map(\.id)).count == measurements.count else {
            throw DataError.invalidData
        }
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
