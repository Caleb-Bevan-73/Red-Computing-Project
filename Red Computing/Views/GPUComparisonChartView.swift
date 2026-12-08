// Renders study controls, GPU plot, rankings, and details from the comparison view model.

import SwiftUI
import Charts

struct GPUComparisonChartView: View {
    @Bindable var viewModel: GPUComparisonViewModel
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("GPU comparison library").font(.title2.bold()).accessibilityAddTraits(.isHeader)
            GuideLink(destination: .gpuLearning) {
                Label("Comparisons are rough estimates and can be wrong. Your results may differ. Learn why.", systemImage: "info.circle")
                    .font(.caption)
                    .frame(minHeight: 44, alignment: .leading)
            }
            if let error = viewModel.loadError {
                ContentUnavailableView("GPU data unavailable", systemImage: "exclamationmark.triangle",
                                       description: Text(error))
            } else {
                GPUStudyControlsView(viewModel: viewModel)
                Menu {
                    Picker("Highlight GPU", selection: $viewModel.selectedGPU) {
                        ForEach(viewModel.highlightOptions) { gpu in Text(gpu.name).tag(gpu.id) }
                    }
                    .pickerStyle(.inline)
                } label: {
                    Label("Highlight GPU: \(viewModel.selectedRecord?.name ?? "None")", systemImage: "chevron.up.chevron.down")
                        .fixedSize(horizontal: false, vertical: true).frame(minHeight: 44)
                }

                DisclosureGroup("Chart scope") {
                    GPUComparisonFiltersView(viewModel: viewModel)
                }
                .disclosureGroupStyle(GPUChartScopeDisclosureStyle())
                if viewModel.noCategoriesSelected {
                    ContentUnavailableView("No GPUs selected", systemImage: "line.3.horizontal.decrease",
                                           description: Text("Select Desktop, Laptop, or Workstation to see GPUs."))
                } else if viewModel.catalog.isEmpty {
                    ContentUnavailableView("No matching GPUs", systemImage: "magnifyingglass",
                                           description: Text("Try a different name, vendor, or release-year range."))
                    Button("Reset filters") { viewModel.resetFilters() }
                } else {
                    if let study = viewModel.selectedStudy {
                        Text(study.displayTitle).font(.headline)
                        Text(study.id == "raster-average" ? "Average relative performance · RTX 4060 = 100 · not FPS" : "Higher \(study.unit) is better")
                            .font(.caption).foregroundStyle(WorkshopTheme.secondaryText)
                    }
                    Text("\(viewModel.measuredGPUIDs.count) with measured inputs · \(viewModel.estimatedCount) estimated")
                        .font(.subheadline.bold())
                    DisclosureGroup("Highlighted GPU details") {
                        GPUSelectionDetailView(viewModel: viewModel)
                    }
                    if viewModel.plottedResults.isEmpty {
                        ContentUnavailableView("No comparable measurements", systemImage: "chart.xyaxis.line",
                                               description: Text("The selected GPUs have no published result in this dataset. Try another test suite. Missing data does not mean zero performance or unsupported hardware."))
                    } else {
                        GPUPerformancePlotView(viewModel: viewModel)
                    }
                    GPUResultListView(viewModel: viewModel)
                    if let study = viewModel.selectedStudy { GPUStudySourceView(study: study) }
                    if !viewModel.unratedGPUs.isEmpty {
                        DisclosureGroup("Not rated in this workload (\(viewModel.unratedGPUs.count))") {
                            Text("These GPUs remain included, but there is no comparable result for this setting. No score is assigned; missing data is not zero performance.")
                                .font(.caption).foregroundStyle(WorkshopTheme.secondaryText)
                            LazyVStack(alignment: .leading, spacing: 8) {
                                ForEach(viewModel.unratedGPUs) { gpu in
                                    Text(gpu.name + " · No comparable result").font(.caption)
                                }
                            }
                        }
                    }


                }

            }
        }
        .onChange(of: locale.identifier, initial: true) { viewModel.updateLocale(locale) }
        .workshopCard()
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// Use the same adaptive, minimum-44-point button treatment as other filters.
// SwiftUI still owns expansion; this style changes only its presentation.
private struct GPUChartScopeDisclosureStyle: DisclosureGroupStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                configuration.isExpanded.toggle()
            } label: {
                HStack(alignment: .firstTextBaseline) {
                    configuration.label
                    Spacer(minLength: 12)
                    Image(systemName: configuration.isExpanded ? "chevron.up" : "chevron.down")
                        .accessibilityHidden(true)
                }
            }
            .buttonStyle(WorkshopButtonStyle())
            .accessibilityValue(configuration.isExpanded ? Text("Expanded") : Text("Collapsed"))
            if configuration.isExpanded {
                configuration.content
            }
        }
    }
}

private struct GPUComparisonFiltersView: View {
    @Bindable var viewModel: GPUComparisonViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ScrollView(.horizontal) {
                HStack(spacing: 14) {
                    Toggle("Desktop", isOn: $viewModel.showDesktop)
                    Toggle("Laptop", isOn: $viewModel.showLaptop)
                    Toggle("Workstation", isOn: $viewModel.showWorkstation)
                }
                .toggleStyle(GPUCheckboxStyle())
                .padding(.vertical, 4)
            }
            Text("Chart scope: workload, test suite, resolution, rendering technology, categories, manufacturers, release years, and estimates.")
                .font(.caption).foregroundStyle(WorkshopTheme.secondaryText)
            Button("Reset chart and ranking filters") { viewModel.resetFilters() }
                .frame(minHeight: 44)
            DisclosureGroup(viewModel.manufacturerSummary) {
                VStack(alignment: .leading, spacing: 4) {
                    Toggle("AMD / ATI", isOn: $viewModel.showAMD)
                    Toggle("NVIDIA", isOn: $viewModel.showNVIDIA)
                    Toggle("Intel", isOn: $viewModel.showIntel)
                }
                .toggleStyle(GPUCheckboxStyle())
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12))
            }
            if viewModel.mode == .raster {
                Toggle("Include estimated results (2014 onward)", isOn: $viewModel.includeEstimates)
                Text("Circles: measured · Diamonds: estimated")
                    .font(.caption).foregroundStyle(WorkshopTheme.secondaryText)
            }
            DisclosureGroup("Release years") {
                Stepper("From \(viewModel.earliestYear.formatted(.number.grouping(.never)))",
                        value: $viewModel.earliestYear, in: 2008...viewModel.latestYear)
                Stepper("Through \(viewModel.latestYear.formatted(.number.grouping(.never)))",
                        value: $viewModel.latestYear, in: viewModel.earliestYear...2026)
            }
        }
    }
}

private struct GPUStudyControlsView: View {
    @Bindable var viewModel: GPUComparisonViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Workload", selection: $viewModel.mode) {
                ForEach(GPUWorkload.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.menu)
            Picker("Test suite", selection: $viewModel.studyID) {
                ForEach(viewModel.availableStudies) { study in
                    Text(study.displayTitle).tag(study.id)
                }
            }
            .pickerStyle(.menu)
            if let study = viewModel.selectedStudy {
                if !study.resolutions.isEmpty {
                    Menu {
                        Picker("Resolution", selection: $viewModel.resolution) {
                            ForEach(study.resolutions, id: \.self) { resolution in Text(resolution).tag(resolution) }
                        }
                        .pickerStyle(.inline)
                    } label: {
                        Label("Resolution: \(viewModel.resolution)", systemImage: "chevron.up.chevron.down")
                            .fixedSize(horizontal: false, vertical: true).frame(minHeight: 44)
                    }
                }
                if study.configurations.count > 1 {
                    Picker("Rendering technology", selection: $viewModel.configuration) {
                        ForEach(study.configurations, id: \.self) { configuration in
                            Text(configuration).tag(configuration)
                        }
                    }
                    .pickerStyle(.menu)
                }
            }
        }
    }
}

struct GPUStudySourceView: View {
    let study: GPUStudy

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(study.displayTitle).font(.headline)
            Text(study.notes).font(.caption).foregroundStyle(WorkshopTheme.secondaryText)
            Text("Published: \(study.published) · Higher \(study.unit) is better")
                .font(.caption.bold())
            if let url = URL(string: study.sourceURL) {
                Link("Benchmark source and test conditions", destination: url)
                    .font(.caption).frame(minHeight: 44, alignment: .leading)
            }
        }
    }
}

private struct GPUCheckboxStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 5) {
                Image(systemName: configuration.isOn ? "checkmark.square.fill" : "square")
                configuration.label
            }
            .font(.subheadline)
            .fixedSize(horizontal: false, vertical: true)
            .frame(minHeight: 44)
            .padding(.vertical, 8)
        }
        .buttonStyle(.plain)
        .accessibilityValue(configuration.isOn ? "Selected" : "Not selected")
        .accessibilityAddTraits(configuration.isOn ? .isSelected : [])
    }
}

private struct GPUPerformancePlotView: View {
    @ScaledMetric(relativeTo: .caption) private var columnWidth = 110
    @ScaledMetric(relativeTo: .body) private var chartHeight = 420
    let viewModel: GPUComparisonViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let reference = viewModel.referencePoint {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Selected GPU", systemImage: "scope")
                        .font(.subheadline.bold())
                        .foregroundStyle(WorkshopTheme.accent)
                    Text(reference.gpu.mobile && reference.gpu.category == .workstation ? "Mobile workstation" : reference.gpu.category.title)
                        .font(.subheadline.bold()).foregroundStyle(WorkshopTheme.secondaryText)
                    Text(reference.gpu.name)
                        .font(.title2.bold())
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("\(reference.measurement.value.formatted(.number.precision(.fractionLength(1)))) \(viewModel.selectedStudy?.unit ?? "")")
                        .font(.title.bold().monospacedDigit())
                        .foregroundStyle(.primary)
                    Text(reference.measurement.estimated == true ? "Estimated result · dashed comparison line" : "Measured inputs · dashed comparison line")
                        .font(.subheadline)
                        .foregroundStyle(WorkshopTheme.secondaryText)
                    Button("Clear selection") { viewModel.referencePointID = nil }
                        .font(.subheadline.bold())
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(WorkshopTheme.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
                .overlay {
                    RoundedRectangle(cornerRadius: 14)
                        .strokeBorder(WorkshopTheme.accent, lineWidth: 2)
                }
            }
            ScrollView(.horizontal) {
                Chart {
                    if let reference = viewModel.referencePoint {
                        RuleMark(y: .value("Reference", reference.measurement.value))
                            .foregroundStyle(Color.primary.opacity(0.7))
                            .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                    }
                    ForEach(viewModel.plottedResults) { result in
                        PointMark(
                            x: .value("Architecture / generation", viewModel.chartPosition(for: result)),
                            y: .value(viewModel.selectedStudy?.unit ?? "Score", result.measurement.value)
                        )
                        .foregroundStyle(by: .value("Manufacturer", result.gpu.vendor.uppercased()))
                        .symbol(result.measurement.estimated == true ? BasicChartSymbolShape.diamond : .circle)
                        .symbolSize(result.id == viewModel.referencePointID || result.gpu.id == viewModel.selectedGPU ? 110 : 35)
                        .accessibilityLabel("\(result.gpu.name) \(result.measurement.context)")
                        .accessibilityValue("\(result.measurement.value.formatted()) \(viewModel.selectedStudy?.unit ?? ""), \(result.measurement.estimated == true ? "estimated" : "measured inputs")")
                    }
                }
                .chartXScale(domain: -0.5...Double(max(1, viewModel.architectures.count)) - 0.5)
                .chartYScale(domain: 0...viewModel.chartMaximum)
                .chartForegroundStyleScale(domain: ["AMD", "NVIDIA", "INTEL"], range: WorkshopTheme.chartColors)
                .chartXAxis {
                    AxisMarks(values: viewModel.architectures.indices.map { Double($0) }) { value in
                        AxisValueLabel {
                            if let position = value.as(Double.self), viewModel.architectures.indices.contains(Int(position)) {
                                Text(viewModel.architectures[Int(position)]).font(.caption).multilineTextAlignment(.center)
                                    .frame(width: columnWidth - 8)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                .chartYAxis { AxisMarks(position: .leading) { AxisGridLine(); AxisTick(); AxisValueLabel().foregroundStyle(WorkshopTheme.secondaryText) } }
                .chartYAxisLabel(viewModel.selectedStudy?.unit ?? "Score")
                .chartLegend(position: .bottom)
                .accessibilityIdentifier("completeGPUChart")
                .chartOverlay { proxy in
                    GeometryReader { geometry in
                        if let anchor = proxy.plotFrame {
                            let origin = geometry[anchor].origin
                            Rectangle().fill(.clear).contentShape(Rectangle())
                                .gesture(SpatialTapGesture().onEnded { tap in
                                    // ChartProxy positions use plot coordinates; remove the surrounding chart's axis inset from the tap.
                                    let location = CGPoint(x: tap.location.x - origin.x, y: tap.location.y - origin.y)
                                    let candidates = viewModel.plottedResults.compactMap { result -> (GPUComparisonPoint, CGFloat)? in
                                        guard let x = proxy.position(forX: viewModel.chartPosition(for: result)),
                                              let y = proxy.position(forY: result.measurement.value) else { return nil }
                                        return (result, hypot(x - location.x, y - location.y))
                                    }
                                    viewModel.selectNearestPoint(candidates.map {
                                        (point: $0.0, distance: Double($0.1))
                                    })
                                })
                                .accessibilityHidden(true)
                        }
                    }
                }
                .frame(width: max(320, CGFloat(viewModel.architectures.count) * columnWidth + 50), height: chartHeight)
                .padding(.top, 36)
            }
            Text("Tap a point or ranked result to select it. Nearby dots are spread sideways within their architecture; height still shows performance.")
                .font(.caption).foregroundStyle(WorkshopTheme.secondaryText)
        }
    }
}

private struct GPUResultListView: View {
    @Bindable var viewModel: GPUComparisonViewModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var rankingsExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Ranked results").font(.headline).accessibilityAddTraits(.isHeader)
            ScopedSearchField(title: "Search GPU rankings", placeholder: "GPU model or architecture",
                              identifier: "gpuSearchField", query: $viewModel.query)
            Text("Search and minimum values affect rankings only. The chart keeps its selected scope. Highlights do not select editor products. Minimum values are saved separately for each test suite.")
                .font(.subheadline).foregroundStyle(WorkshopTheme.secondaryText)
            Text("Results: \(viewModel.filteredResults.count) of \(viewModel.plottedResults.count) measurements · \(viewModel.selectedStudy?.unit ?? "Score") order")
                .font(.caption).accessibilityIdentifier("gpuSearchCount")
            FilterBarView(filters: viewModel.filters, scope: "GPU benchmark rankings", identifier: "gpuFilters",
                          resultCount: viewModel.filteredResults.count, totalCount: viewModel.plottedResults.count)
            if viewModel.highlightIsHidden {
                Text("Highlighted GPU hidden by search, filters, or chart scope: \(viewModel.selectedRecord?.name ?? viewModel.selectedGPU). The selection is retained.")
                    .accessibilityIdentifier("hiddenGPUHighlight")
                Button("Clear Search and Filters to show highlighted GPU") { viewModel.query = ""; viewModel.filters.reset() }
                    .buttonStyle(WorkshopButtonStyle())
            } else if viewModel.selectedRecord == nil && !viewModel.selectedGPU.isEmpty {
                Text("The highlighted GPU is unavailable in the current dataset.")
            }
            if viewModel.textMatchCount == 0 {
                Text("No GPU rankings match. Change the search or chart scope.")
            } else if viewModel.filteredResults.isEmpty {
                Text("Text matches are excluded by active filters. Reset Filters or change the minimum benchmark value.")
            }
            DisclosureGroup("Ranked measurements (\(viewModel.filteredResults.count))", isExpanded: $rankingsExpanded) {
                LazyVStack(alignment: .leading, spacing: 8) {
                    // Rows identify measurements, not just GPUs: one card can have several tested
                    // systems/results. Selecting a row keeps that precise measurement as the reference.
                    ForEach(viewModel.filteredResults) { point in
                        Button { viewModel.selectPoint(point) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                // Change row arrangement for accessibility sizes instead of truncating the
                                // hardware name or score. The values and selection action stay the same.
                                let layout = dynamicTypeSize.isAccessibilitySize
                                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                                    : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
                                layout {
                                    Text(point.gpu.name).fixedSize(horizontal: false, vertical: true)
                                    if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
                                    Text("\(point.measurement.value.formatted(.number.precision(.fractionLength(1)))) \(viewModel.selectedStudy?.unit ?? "")")
                                        .bold().monospacedDigit()
                                }
                                Text(point.measurement.estimated == true ? "Estimated · not a measured benchmark" : "Measured inputs")
                                    .font(.caption.bold())
                                if !point.measurement.context.isEmpty { Text(point.measurement.context).font(.caption) }
                                if let low = point.measurement.low { Text("1% low: \(low.formatted()) FPS").font(.caption) }
                                if point.id == viewModel.referencePointID { Label("Selected", systemImage: "checkmark.circle.fill") }
                            }
                            .padding(8).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .background(point.id == viewModel.referencePointID ? WorkshopTheme.accent.opacity(0.12) : Color.clear)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("gpuRanking-" + point.id)
                        .accessibilityAddTraits(point.id == viewModel.referencePointID ? .isSelected : [])
                    }
                }
            }
        }
        // Reveal matching rows for an explicit refinement without making the full catalog bury later guides.
        .onChange(of: viewModel.query) { _, query in
            if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { rankingsExpanded = true }
        }
        .onChange(of: viewModel.filters.activeCount) { _, count in
            if count > 0 { rankingsExpanded = true }
        }
    }
}

struct GPUSelectionDetailView: View {
    let viewModel: GPUComparisonViewModel

    var body: some View {
        if let gpu = viewModel.selectedRecord {
            VStack(alignment: .leading, spacing: 8) {
                Text(gpu.name).font(.headline)
                Text(gpu.detail).font(.caption).foregroundStyle(WorkshopTheme.secondaryText)
                if gpu.aggregate == true {
                    Text("This is a median across tested configurations, not a result for an individual VRAM or laptop power variant.")
                        .font(.caption).foregroundStyle(WorkshopTheme.secondaryText)
                }
                if gpu.mobile {
                    Text("Laptop performance depends on configured power, cooling, and the tested system. Desktop results are never assigned to laptop variants.")
                        .font(.caption).foregroundStyle(WorkshopTheme.secondaryText)
                }
                if viewModel.selectedResults.isEmpty {
                    Text("No measurement for this GPU in the selected test.").font(.subheadline)
                } else {
                    ForEach(viewModel.selectedResults) { result in
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(result.measurement.value.formatted(.number.precision(.fractionLength(1)))) \(viewModel.selectedStudy?.unit ?? "")")
                                .font(.title3.bold()).monospacedDigit()
                            if let method = result.measurement.estimateMethod {
                                Text("How we estimated this: " + method).font(.caption)
                            }
                            if !result.measurement.context.isEmpty {
                                Text(result.measurement.context).font(.caption)
                            }
                            if let source = result.measurement.sourceURL, let url = URL(string: source) {
                                Link("Individual result and test-system source", destination: url)
                                    .frame(minHeight: 44)
                            }

                        }
                    }
                }
                if let url = URL(string: gpu.sourceURL) {
                    Link("GPU catalog source", destination: url)
                        .font(.caption).frame(minHeight: 44, alignment: .leading)
                }
                if !viewModel.selectedGPUStudies.isEmpty {
                    DisclosureGroup("Available tests for this GPU") {
                        ForEach(viewModel.selectedGPUStudies) { study in
                            Button(study.title) { viewModel.selectStudy(study) }
                                .font(.caption).frame(minHeight: 44, alignment: .leading)
                        }
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(WorkshopTheme.accent.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
        }
    }
}

struct GPUCatalogListView: View {
    @Bindable var viewModel: GPUComparisonViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("GPU catalog").font(.title3.bold())
            Toggle("Only GPUs measured in this test", isOn: $viewModel.measuredOnly)
            Text("\(viewModel.visibleCatalog.count) matching entries. Select any entry to inspect its measurements.")
                .font(.caption).foregroundStyle(WorkshopTheme.secondaryText)
            LazyVStack(alignment: .leading, spacing: 4) {
                // The page is a view-model prefix of prepared matches. Show More grows that
                // prefix without changing filters, selecting a GPU, or inventing missing scores.
                ForEach(viewModel.catalogPage) { gpu in
                    Button {
                        viewModel.selectedGPU = gpu.id
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(gpu.name).font(.subheadline.bold())
                            Text(gpu.detail).font(.caption).foregroundStyle(WorkshopTheme.secondaryText)
                            Text(viewModel.measuredGPUIDs.contains(gpu.id) ? "Measured in this test" : "No comparable measurement")
                                .font(.caption)
                        }
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(gpu.id == viewModel.selectedGPU ? WorkshopTheme.accent.opacity(0.12) : Color.clear)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(gpu.id == viewModel.selectedGPU ? .isSelected : [])
                }
            }
            if viewModel.catalogLimit < viewModel.visibleCatalog.count {
                Button("Show 50 more GPUs") { viewModel.catalogLimit += 50 }
            }
        }
    }
}

#Preview {
    NavigationStack {
    ScrollView {
        GPUComparisonChartView(viewModel: GPUComparisonViewModel())
            .padding()
    }
}

}

#Preview("Selected comparison point") {
    let model = GPUComparisonViewModel()
    let _ = model.plottedResults.first.map { model.selectPoint($0) }
    GPUPerformancePlotView(viewModel: model).padding()
}
