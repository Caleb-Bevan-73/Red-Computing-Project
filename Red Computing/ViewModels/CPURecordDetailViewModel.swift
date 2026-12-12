// Resolves immutable CPU reference routes without owning comparison controls or a second build.
// Resolve a CPU detail reference against the asynchronously loaded comparison dataset.
// A missing record or load failure becomes presentation state rather than a forced unwrap.

import Foundation
import Observation

// Observation makes properties read by a view participate in its automatic UI updates.
@MainActor
@Observable
final class CPURecordDetailViewModel {
    private let reference: CPURecordReference
    private var didLoad = false
    private(set) var cpu: CPURecord?
    private(set) var result: CPUComparisonPoint?
    private(set) var study: CPUStudy?
    // Readable load-failure state; nil means there is no currently published loading error.
    private(set) var loadError: String?

    // Retain the exact CPU/study reference needed to resolve the detail screen.
    init(reference: CPURecordReference) {
        self.reference = reference
    }

    // Resolve the requested catalog record and optional study result from the shared validated dataset.
    func load() async {
        guard !didLoad else { return }
        // One attempt belongs to this immutable route/view-model lifetime. This detail
        // model has no retry action; the comparison screen owns the separate retryable loading flow.
        didLoad = true
        do {
            let data = try await CPUDataStore.shared.load()
            guard let record = data.catalog.first(where: { $0.id == reference.cpuID }) else {
                loadError = String(localized: "This CPU reference is no longer in the bundled catalog.")
                return
            }
            cpu = record
            // The route captures study and estimate visibility when the link was made.
            // Resolve from those values, rather than borrowing mutable controls from Compare.
            study = data.studies.first { $0.id == reference.studyID }
            if let measurement = data.measurements.first(where: {
                $0.cpuID == reference.cpuID && $0.studyID == reference.studyID && (reference.includeEstimates || !$0.estimated)
            }) {
                result = CPUComparisonPoint(cpu: record, measurement: measurement)
            }
        } catch {
            loadError = error.localizedDescription
        }
    }
}
