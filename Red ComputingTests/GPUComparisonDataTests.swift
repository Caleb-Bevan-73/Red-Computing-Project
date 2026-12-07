import Foundation
import Testing
@testable import Red_Computing

/// Data-only coverage retained from David’s comparison tests during staged integration.
@MainActor
struct GPUComparisonDataTests {
    @Test func bundledCatalogLoadsAndPreservesVariants() throws {
        let data = try GPUComparisonDataset.load()
        try data.validate()
        #expect(data.catalog.count > 1500)
        #expect(data.measurements.count > 600)
        #expect(Set(data.studies.map(\.mode)) == Set(GPUWorkload.allCases))
        #expect(data.catalog.contains { $0.year == 2008 && $0.vendor == "amd" })
        #expect(data.catalog.contains { $0.year == 2008 && $0.vendor == "nvidia" })
        #expect(data.catalog.contains { $0.name == "Arc A350M" && $0.category == .laptop })
        #expect(!data.catalog.contains { $0.vendor == "intel" && !$0.name.contains("Arc ") })
        let desktop = try #require(data.catalog.first { $0.name == "GeForce RTX 4090" })
        let laptop = try #require(data.catalog.first { $0.name == "GeForce RTX 4090 Mobile" })
        #expect(desktop.id != laptop.id)
        #expect(desktop.memoryGB == 24 && laptop.memoryGB == 16)
        let arc8 = try #require(data.catalog.first { $0.name == "Arc A770 8 GB" })
        let arc16 = try #require(data.catalog.first { $0.name == "Arc A770" })
        #expect(arc8.id != arc16.id && arc8.memoryGB == 8 && arc16.memoryGB == 16)
        #expect(!data.measurements.contains { $0.gpuID == laptop.id && $0.studyID == "raster-current" && $0.estimated != true })
        let amd4 = try #require(data.catalog.first { $0.name == "Radeon RX 5500 XT" })
        let amd8 = try #require(data.catalog.first { $0.name == "Radeon RX 5500 XT 8 GB" })
        #expect(amd4.memoryGB == 4 && amd8.memoryGB == 8)
    }

    @Test func invalidSQLiteIsRejected() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data("not a SQLite database".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(throws: (any Error).self) { try GPUComparisonDataset.load(databaseURL: url) }
    }
}
