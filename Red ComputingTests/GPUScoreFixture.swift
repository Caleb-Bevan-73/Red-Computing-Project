// Provides small GPU datasets with explicit scores so comparison tests do not depend on bundled data.
// Keep expected GPU score fixtures separate from production measurement lookup.
// These reference values let the comparison cases check normalization and retained measured evidence.

import Foundation
@testable import Red_Computing

struct GPUScoreFixture {
    // Identifies this value within its owning collection or stored snapshot.
    let id: String
    let fullHD: Double
    let quadHD: Double
    let ultraHD: Double

    static let sample = [
        Self(id: "RTX 4070 Super", fullHD: 126.7, quadHD: 91.2, ultraHD: 49.2),
        Self(id: "RTX 3070", fullHD: 87.2, quadHD: 58.2, ultraHD: 26.2),
        Self(id: "RX 7800 XT", fullHD: 118.4, quadHD: 84.7, ultraHD: 45.1)
    ]
}

extension GPUComparisonDataset {
    static func fixture(_ scores: [GPUScoreFixture]) -> Self {
        // Simplified fixture metadata is independent of these product-like labels.
        // Use bundled-data tests for hardware facts; this fixture isolates score/search behavior.
        let catalog = scores.map { score in
            GPURecord(id: score.id, name: score.id, vendor: "amd",
                      architecture: score.id.hasPrefix("RTX 3") ? "Ampere" : "Test",
                      category: .desktop, mobile: false, year: 2022, memoryGB: nil,
                      memoryType: nil, powerW: nil, sourceURL: "")
        }
        let study = GPUStudy(id: "fixture", mode: .raster, title: "Measured fixture", unit: "FPS",
                             sourceURL: "", notes: "Test data only", resolutions: ["1080p", "1440p", "4K"],
                             configurations: ["Standard"], published: "2026")
        let measurements = scores.flatMap { score in
            [("1080p", score.fullHD), ("1440p", score.quadHD), ("4K", score.ultraHD)].map { resolution, value in
                GPUMeasurement(id: score.id + "-" + resolution, gpuID: score.id, studyID: study.id,
                               value: value, resolution: resolution, configuration: "Standard",
                               context: "", low: nil, sourceURL: nil)
            }
        }
        return Self(catalog: catalog, studies: [study], measurements: measurements)
    }
}

@MainActor
extension GPUComparisonViewModel {
    convenience init(scores: [GPUScoreFixture], locale: Locale = .current) {
        self.init(data: .fixture(scores), locale: locale)
    }
}
