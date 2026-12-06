import Foundation
import Observation

@MainActor
@Observable
final class GPUComparisonViewModel {
    var resolution: GPUResolution = .quadHD { didSet { updateRanking() } }
    var selectedGPU: String
    var query = "" { didSet { applySearch() } }
    let filters = FilterViewModel()
    private(set) var textMatchCount = 0
    private(set) var benchmarks: [GPUBenchmark]
    private(set) var rankedResults: [GPUBenchmark] = []
    private(set) var filteredResults: [GPUBenchmark] = []
    let architectures = GPUBenchmark.architectures
    @ObservationIgnored private var locale: Locale
    @ObservationIgnored private var records: [SearchRecord<GPUBenchmark>] = []

    convenience init() { self.init(benchmarks: GPUBenchmark.snapshot) }

    init(benchmarks: [GPUBenchmark], locale: Locale = .current) {
        self.benchmarks = benchmarks
        self.locale = Locale(identifier: locale.identifier)
        selectedGPU = benchmarks.first { $0.id == "RTX 4070 Super" }?.id ?? benchmarks.first?.id ?? ""
        filters.onChange = { [weak self] in self?.applySearch() }
        prepare()
    }

    var selectedBenchmark: GPUBenchmark? { benchmarks.first { $0.id == selectedGPU } }
    var highlightIsHidden: Bool {
        selectedBenchmark != nil && !filteredResults.contains { $0.id == selectedGPU }
    }

    func replaceBenchmarks(_ benchmarks: [GPUBenchmark]) {
        self.benchmarks = benchmarks
        prepare()
    }

    func updateLocale(_ locale: Locale) {
        guard self.locale.identifier != locale.identifier else { return }
        self.locale = Locale(identifier: locale.identifier)
        prepare()
    }

    private func prepare() {
        records = benchmarks.map { SearchAdapters.benchmark($0, locale: locale) }
        updateRanking()
    }

    private func updateRanking() {
        let definitions = FilterAdapters.benchmarks(at: resolution)
        filters.synchronize(definitions.map { $0.facet(in: benchmarks, locale: locale) }, locale: locale)
        rankedResults = benchmarks.sorted {
            let first = $0.fps(at: resolution), second = $1.fps(at: resolution)
            return first == second ? $0.id < $1.id : first > second
        }
        applySearch()
    }

    private func applySearch() {
        let query = SearchQuery(query, locale: locale)
        let ids = Set(records.filter { $0.matches(query) }.map { $0.item.id })
        textMatchCount = ids.count
        let definitions = FilterAdapters.benchmarks(at: resolution)
        filteredResults = rankedResults.filter {
            ids.contains($0.id) && FilterEngine.matches($0, definitions: definitions, criteria: filters.criteria)
        }
    }
}
