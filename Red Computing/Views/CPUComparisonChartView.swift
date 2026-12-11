// Composes CPU controls, study-scoped plots, searchable rankings, and provenance.

import SwiftUI
import Charts

struct CPUComparisonChartView: View {
    @Bindable var viewModel: CPUComparisonViewModel
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("CPU comparison library").font(.title2.bold()).accessibilityAddTraits(.isHeader)
            GuideLink(destination: GuideDestination(id: "cpu-comparisons")) {
                Label("Read about CPU sources, workloads, and estimates", systemImage: "info.circle")
                    .frame(minHeight: 44, alignment: .leading)
            }
            if viewModel.isLoading {
                ProgressView("Loading CPU snapshot")
            } else if let error = viewModel.loadError {
                ContentUnavailableView("CPU data unavailable", systemImage: "exclamationmark.triangle", description: Text(error))
                Button("Retry CPU data") { Task { await viewModel.retry() } }.buttonStyle(WorkshopButtonStyle())
            } else {
                CPUStudyControls(viewModel: viewModel)
                DisclosureGroup("CPU chart scope") { CPUChartScope(viewModel: viewModel) }
                    .disclosureGroupStyle(WorkshopDisclosureStyle())
                if let study = viewModel.selectedStudy {
                    Text(study.title).font(.headline).accessibilityIdentifier("cpuStudyTitle")
                    LinkedGuideText("Study-relative index · not FPS · higher is better. Scores from different studies are not comparable.")
                        .font(.caption)
                    Text("\(viewModel.measuredCount) measured inputs · \(viewModel.estimatedCount) estimates")
                        .accessibilityIdentifier("cpuPlottedCount")
                    if viewModel.plottedResults.isEmpty {
                        ContentUnavailableView("No comparable CPU results", systemImage: "chart.xyaxis.line",
                            description: Text("Try a different study or scope. Missing scores are not zero performance. The catalog remains available below."))
                    } else {
                        CPUPerformancePlot(points: viewModel.plottedResults, maximum: viewModel.chartMaximum,
                                           selectedCPU: viewModel.selectedCPU)
                    }
                    CPUHighlightedResult(viewModel: viewModel)
                    CPURankings(viewModel: viewModel)
                    Text(study.notes).font(.caption).foregroundStyle(WorkshopTheme.secondaryText)
                    if let url = URL(string: study.sourceURL) {
                        Link("Benchmark study (External)", destination: url).frame(minHeight: 44)
                    }
                }
                Text("\(viewModel.unratedCount) scoped CPUs have no included result in this study. Browse their specifications without an invented score.")
                    .font(.caption)
                CPUCatalogRows(viewModel: viewModel)
                DisclosureGroup("CPU data sources and license notices") {
                    Text(viewModel.sourceNotice).font(.caption).textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .disclosureGroupStyle(WorkshopDisclosureStyle())
            }
        }
        .workshopCard()
        .task { await viewModel.loadIfNeeded() }
        .onChange(of: locale.identifier, initial: true) { viewModel.updateLocale(locale) }
    }
}

// Shared supported disclosure styling preserves the native expanded/collapsed state.
struct WorkshopDisclosureStyle: DisclosureGroupStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Button { configuration.isExpanded.toggle() } label: {
                HStack(alignment: .firstTextBaseline) {
                    configuration.label
                    Spacer(minLength: 12)
                    Image(systemName: configuration.isExpanded ? "chevron.up" : "chevron.down")
                        .accessibilityHidden(true)
                }
            }
            .buttonStyle(WorkshopButtonStyle())
            // Expose the actual disclosure state while keeping its label and content
            // supplied by DisclosureGroup. Styling does not introduce a second expansion owner.
            .accessibilityValue(configuration.isExpanded ? Text("Expanded") : Text("Collapsed"))
            if configuration.isExpanded { configuration.content }
        }
    }
}

private struct CPUStudyControls: View {
    @Bindable var viewModel: CPUComparisonViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("CPU workload", selection: $viewModel.mode) {
                ForEach(CPUWorkload.allCases) { mode in Text(mode.title).tag(mode) }
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("cpuWorkload")
            Picker("CPU test suite", selection: $viewModel.studyID) {
                ForEach(viewModel.availableStudies) { study in Text(study.title).tag(study.id) }
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("cpuStudy")
        }
    }
}

struct CPUChartScope: View {
    @Bindable var viewModel: CPUComparisonViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("CPU manufacturer", selection: $viewModel.vendor) {
                Text("AMD and Intel").tag("all")
                Text("AMD").tag("amd")
                Text("Intel").tag("intel")
            }.pickerStyle(.menu)
            Picker("CPU category", selection: $viewModel.category) {
                Text("All categories").tag("all")
                Text("Desktop").tag("desktop")
                Text("Laptop").tag("laptop")
                Text("Workstation").tag("workstation")
            }.pickerStyle(.menu)
            Picker("First CPU release year", selection: $viewModel.earliestYear) {
                ForEach(2008...2026, id: \.self) { year in Text(String(year)).tag(year) }
            }.pickerStyle(.menu)
            Picker("Last CPU release year", selection: $viewModel.latestYear) {
                ForEach(2008...2026, id: \.self) { year in Text(String(year)).tag(year) }
            }.pickerStyle(.menu)
            if viewModel.earliestYear > viewModel.latestYear {
                Text("The first year is after the last year. Choose a valid range to see results.")
            }
            Toggle("Include CPU estimates", isOn: $viewModel.includeEstimates)
                .accessibilityIdentifier("cpuEstimates")
            Button("Reset CPU chart and ranking filters") { viewModel.resetFilters() }
                .buttonStyle(WorkshopButtonStyle())
        }
    }
}

private struct CPUPerformancePlot: View {
    let points: [CPUComparisonPoint]
    let maximum: Double
    let selectedCPU: String
    @ScaledMetric(relativeTo: .body) private var plotHeight = 260

    var body: some View {
        Chart(points) { point in
            PointMark(x: .value("Release year", point.cpu.year), y: .value("Study-relative index", point.measurement.value))
                .foregroundStyle(point.cpu.vendor == "amd" ? WorkshopTheme.accent : Color.blue)
                .symbol(point.measurement.estimated ? .diamond : .circle)
                .symbolSize(point.cpu.id == selectedCPU ? 100 : 28)
                .accessibilityLabel(point.cpu.name)
                .accessibilityValue("\(point.measurement.value.formatted()) index, \(point.measurement.estimated ? "estimated" : "measured input"), released \(String(point.cpu.year))")
        }
        .chartXScale(domain: 2007.5...2026.5)
        .chartYScale(domain: 0...maximum)
        .chartXAxis {
            AxisMarks(values: [2008, 2012, 2016, 2020, 2026]) { value in
                AxisGridLine()
                AxisTick()
                AxisValueLabel { if let year = value.as(Int.self) { Text(String(year)) } }
            }
        }
        .chartXAxisLabel("CPU release year")
        .chartYAxisLabel("Study-relative index")
        .frame(height: plotHeight)
        Text("AMD: red · Intel: blue · Circle: measured input · Diamond: estimate. Choose a ranking below to highlight a processor.")
            .font(.caption).foregroundStyle(WorkshopTheme.secondaryText)
    }
}

private struct CPUHighlightedResult: View {
    let viewModel: CPUComparisonViewModel

    var body: some View {
        if let cpu = viewModel.selectedRecord {
            DisclosureGroup("Highlighted CPU: \(cpu.name)") {
                CPURecordDetailContent(cpu: cpu, result: viewModel.selectedResult)
                if viewModel.highlightIsHidden {
                    Text("The highlighted CPU is hidden by the current study, scope, search, or ranking filter. Your selection is retained.")
                }
            }
            .disclosureGroupStyle(WorkshopDisclosureStyle())
        }
    }
}

private struct CPURankings: View {
    @Bindable var viewModel: CPUComparisonViewModel
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("CPU rankings").font(.title3.bold()).accessibilityAddTraits(.isHeader)
            TextField("Search CPU names and specifications", text: $viewModel.query, axis: .vertical)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .frame(minHeight: 44).focused($searchFocused)
                .accessibilityIdentifier("cpuSearchField")
            if searchFocused {
                Button("Done Editing CPU Search") { searchFocused = false }.buttonStyle(WorkshopButtonStyle())
            }
            if !viewModel.query.isEmpty {
                Button("Clear CPU Search") { viewModel.query = "" }.buttonStyle(WorkshopButtonStyle())
            }
            Text("Search and minimum narrow rankings, not the chart.").font(.caption)
            FilterBarView(filters: viewModel.filters, scope: "CPU rankings", identifier: "cpuFilters",
                          resultCount: viewModel.rankedResults.count, totalCount: viewModel.plottedResults.count)
            Text("\(viewModel.rankedResults.count) matching CPU results").accessibilityIdentifier("cpuRankingCount")
            if viewModel.rankedResults.isEmpty { Text("No matching CPU rankings. Try another search, study, or filter.") }
            // The view model paginates rankings. Lay out the current page together
            // so live text-metric changes do not depend on row materialization.
            VStack(alignment: .leading, spacing: 12) {
                ForEach(viewModel.rankingsPage) { point in
                    HStack(alignment: .top) {
                        Button {
                            viewModel.selectedCPU = point.cpu.id
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(point.cpu.name).font(.headline)
                                Text("\(point.measurement.value.formatted()) index · \(point.measurement.estimated ? "Estimated" : "Measured input")")
                                    .font(.subheadline)
                            }
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Highlight \(point.cpu.name), \(point.measurement.value.formatted()) index, \(point.measurement.estimated ? "estimated" : "measured input")")
                        // Highlighting and opening details are separate actions. The detail route captures
                        // the current study/estimate scope without creating another mutable comparison workspace.
                        GuideLink(destination: .cpuRecord(point.cpu.id, studyID: viewModel.studyID,
                                                          includeEstimates: viewModel.includeEstimates)) {
                            Image(systemName: "info.circle").frame(minWidth: 44, minHeight: 44)
                        }
                        .accessibilityLabel("Details and sources for \(point.cpu.name)")
                    }
                    Divider()
                }
            }
            if viewModel.rankingsPage.count < viewModel.rankedResults.count {
                Button("Show more CPU rankings") { viewModel.rankingLimit += 30 }.buttonStyle(WorkshopButtonStyle())
            }
        }
    }
}

struct CPUCatalogRows: View {
    @Bindable var viewModel: CPUComparisonViewModel

    var body: some View {
        DisclosureGroup("CPU catalog (\(viewModel.visibleCatalog.count))") {
            Text("Wikipedia specification snapshot · 2008–2026 · not every SKU. Search matches names and recorded specifications. Unrated entries have no comparable included score.")
                .font(.caption)
            LazyVStack(alignment: .leading, spacing: 12) {
                ForEach(viewModel.catalogPage) { cpu in
                    GuideLink(destination: .cpuRecord(cpu.id, studyID: viewModel.studyID,
                                                      includeEstimates: viewModel.includeEstimates)) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(cpu.name).font(.headline)
                            Text(cpu.detail).font(.caption).foregroundStyle(WorkshopTheme.secondaryText)
                        }
                        .fixedSize(horizontal: false, vertical: true).frame(minHeight: 44, alignment: .leading)
                    }
                    Divider()
                }
            }
            if viewModel.catalogPage.count < viewModel.visibleCatalog.count {
                Button("Show more CPU catalog entries") { viewModel.catalogLimit += 40 }.buttonStyle(WorkshopButtonStyle())
            }
        }
        .disclosureGroupStyle(WorkshopDisclosureStyle())
    }
}

struct CPURecordDestinationView: View {
    @State private var viewModel: CPURecordDetailViewModel

    init(reference: CPURecordReference) {
        _viewModel = State(initialValue: CPURecordDetailViewModel(reference: reference))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let error = viewModel.loadError {
                    ContentUnavailableView("CPU reference unavailable", systemImage: "cpu", description: Text(error))
                } else if let cpu = viewModel.cpu {
                    CPURecordDetailContent(cpu: cpu, result: viewModel.result)
                    if let study = viewModel.study {
                        Text(study.title).font(.headline)
                        if let url = URL(string: study.sourceURL) {
                            Link("CPU benchmark source (External)", destination: url).frame(minHeight: 44)
                        }
                    }
                } else {
                    ProgressView("Loading CPU reference")
                }
            }
            .padding(24).frame(maxWidth: 750, alignment: .leading).frame(maxWidth: .infinity)
        }
        .navigationTitle(viewModel.cpu?.name ?? "CPU reference").navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.load() }
    }
}

private struct CPURecordDetailContent: View {
    let cpu: CPURecord
    let result: CPUComparisonPoint?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(cpu.name).font(.title2.bold())
            Text(cpu.detail)
            Text("Source release date: \(cpu.releaseText)")
            if let cores = cpu.cores { LinkedGuideText("\(cores) cores") }
            if let threads = cpu.threads { LinkedGuideText("\(threads) threads") }
            if let base = cpu.baseGHz { LinkedGuideText("Base: \(base.formatted()) GHz") }
            if let boost = cpu.boostGHz { LinkedGuideText("Boost: \(boost.formatted()) GHz") }
            if let socket = cpu.socket { LinkedGuideText("Socket: \(socket)") }
            if let memory = cpu.memory { LinkedGuideText("Memory: \(memory)") }
            if let power = cpu.power { LinkedGuideText("Source power specification: \(power)") }
            if let cache = cpu.cache { LinkedGuideText("Cache: \(cache)") }
            if let result {
                Text("\(result.measurement.value.formatted()) index · \(result.measurement.estimated ? "Estimated" : "Measured input")").font(.headline)
                Text(result.measurement.method).font(.subheadline).textSelection(.enabled)
            } else {
                Text("Not rated in the selected study and scope. No score is assigned.")
            }
            Text("Specifications and dates are imported source facts, not a compatibility guarantee. Check the exact system and vendor documentation before buying.")
                .font(.caption)
            if let url = URL(string: cpu.sourceURL) {
                Link("Wikipedia specification source (External)", destination: url).frame(minHeight: 44)
            }
            if let revision = cpu.sourceRevision { Text("Wikipedia revision: \(revision)").font(.caption) }
            GuideLink(destination: GuideDestination(id: "cpu-compatibility")) { Text("Check CPU compatibility") }
                .buttonStyle(WorkshopButtonStyle())
        }
    }
}

struct CPUCatalogView: View {
    // Catalog browsing has independent presentation state. Changing its query or
    // scope does not replace the controls retained by the main Compare tab.
    @State private var viewModel = CPUComparisonViewModel(category: "all")
    @Environment(\.locale) private var locale
    @FocusState private var searchFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("AMD and Intel CPU catalog").font(.title2.bold())
                LinkedGuideText("Browse CPU specifications separately from benchmark rankings. Available results depend on study and scope; no score means unrated.")
                if let error = viewModel.loadError {
                    Text(error)
                    Button("Retry CPU data") { Task { await viewModel.retry() } }.buttonStyle(WorkshopButtonStyle())
                } else if viewModel.isLoading {
                    ProgressView("Loading CPU catalog")
                } else {
                    TextField("Search CPU catalog", text: $viewModel.query, axis: .vertical)
                        .frame(minHeight: 44).focused($searchFocused)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    if searchFocused { Button("Done") { searchFocused = false }.buttonStyle(WorkshopButtonStyle()) }
                    CPUChartScope(viewModel: viewModel)
                    CPUCatalogRows(viewModel: viewModel)
                }
            }
            .padding(24).frame(maxWidth: 850).frame(maxWidth: .infinity)
        }
        .navigationTitle("CPU catalog")
        .task { await viewModel.loadIfNeeded() }
        .onChange(of: locale.identifier, initial: true) { viewModel.updateLocale(locale) }
    }
}
