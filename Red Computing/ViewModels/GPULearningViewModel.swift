// Loads read-only study explanations and bundled source notices for the GPU learning screen.
// Prepare the available GPU study descriptions and source notice for educational screens.
// Dataset loading errors are exposed to the view instead of presenting an empty success state.

import Foundation
import Observation

/// Read-only learning presentation. Browsing explanations never changes the canonical comparison controls.
@MainActor
@Observable
final class GPULearningViewModel {
    let studies: [GPUStudy]
    // Readable load-failure state; nil means there is no currently published loading error.
    let loadError: String?
    let sourceNotice: String

    // Prepare study descriptions and the bundled source notice, retaining a readable failure state when
    // loading fails.
    init(bundle: Bundle = .main) {
        // Use the shared cached dataset for study descriptions. The bundle argument
        // below controls notice lookup; it does not replace the benchmark dataset.
        switch GPUComparisonDataset.bundled {
        case .success(let data):
            studies = data.studies
            loadError = nil
        case .failure(let error):
            studies = []
            loadError = error.localizedDescription
        }
        if let url = bundle.url(forResource: "GPUDataNotice", withExtension: "txt"),
           let notice = try? String(contentsOf: url, encoding: .utf8) {
            sourceNotice = notice
        } else {
            sourceNotice = String(localized: "The bundled source notice is unavailable.")
        }
    }
}
