import SwiftUI
import Charts

struct GPUComparisonChartView: View {
    @Bindable var viewModel: GPUComparisonViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("GPU comparison library").font(.title2.bold())
            NavigationLink {
                GPULearningView()
            } label: {
                Label("Comparisons are rough estimates and can be wrong. Your results may differ. Learn why.", systemImage: "info.circle")
                    .font(.caption)
            }
            if let error = viewModel.loadError {
                ContentUnavailableView("GPU data unavailable", systemImage: "exclamationmark.triangle",
                                       description: Text(error))
            } else {
                GPUComparisonFiltersView(viewModel: viewModel)
                GPUStudyControlsView(viewModel: viewModel)
                if viewModel.noCategoriesSelected {
                    ContentUnavailableView("No GPUs selected", systemImage: "line.3.horizontal.decrease",
                                           description: Text("Select Desktop, Laptop, or Workstation to see GPUs."))
                } else if viewModel.matchedCount == 0 {
                    ContentUnavailableView("No matching GPUs", systemImage: "magnifyingglass",
                                           description: Text("Try a different name, vendor, or release-year range."))
                    Button("Reset filters") { viewModel.resetFilters() }
                } else {
                    if let study = viewModel.selectedStudy {
                        Text(study.displayTitle).font(.headline)
                        Text(study.id == "raster-average" ? "Average relative performance · RTX 4060 = 100 · not FPS" : "Higher \(study.unit) is better")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Text("\(viewModel.measuredGPUIDs.count) with measured inputs · \(viewModel.estimatedCount) estimated")
                        .font(.subheadline.bold())
                    if viewModel.plottedResults.isEmpty {
                        ContentUnavailableView("No comparable measurements", systemImage: "chart.xyaxis.line",
                                               description: Text("The selected GPUs have no published result in this dataset. Try another test suite. Missing data does not mean zero performance or unsupported hardware."))
                    } else {
                        GPUPerformancePlotView(viewModel: viewModel)
                        GPUResultListView(viewModel: viewModel)
                    }
                    if !viewModel.unratedGPUs.isEmpty {
                        DisclosureGroup("Not rated in this workload (\(viewModel.unratedGPUs.count))") {
                            Text("These GPUs remain included, but there is no comparable result for this setting. No score is assigned; missing data is not zero performance.")
                                .font(.caption).foregroundStyle(.secondary)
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
        .pickerStyle(.menu)
        .frame(maxWidth: .infinity, alignment: .leading)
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
            TextField("Search GPU, architecture, or memory", text: $viewModel.query)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel("Search GPU catalog")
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
                    .font(.caption).foregroundStyle(.secondary)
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
            if viewModel.mode != .raster {
            Picker("Test suite", selection: $viewModel.studyID) {
                ForEach(viewModel.availableStudies) { study in
                    Text(study.displayTitle).tag(study.id)
                }
            }
            }
            if let study = viewModel.selectedStudy {
                if !study.resolutions.isEmpty {
                    Picker("Resolution / preset", selection: $viewModel.resolution) {
                        ForEach(study.resolutions, id: \.self) { resolution in
                            Text(resolution).tag(resolution)
                        }
                    }
                }
                if study.configurations.count > 1 {
                    Picker("Rendering technology", selection: $viewModel.configuration) {
                        ForEach(study.configurations, id: \.self) { configuration in
                            Text(configuration).tag(configuration)
                        }
                    }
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
            Text(study.notes).font(.caption).foregroundStyle(.secondary)
            Text("Published: \(study.published) · Higher \(study.unit) is better")
                .font(.caption.bold())
            if let url = URL(string: study.sourceURL) {
                Link("Benchmark source and test conditions", destination: url).font(.caption)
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
            .fixedSize()
            .padding(.vertical, 8)
        }
        .buttonStyle(.plain)
        .accessibilityValue(configuration.isOn ? "Selected" : "Not selected")
        .accessibilityAddTraits(configuration.isOn ? .isSelected : [])
    }
}

private struct GPUPerformancePlotView: View {
    @ScaledMetric(relativeTo: .caption) private var columnWidth = 110
    let viewModel: GPUComparisonViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let reference = viewModel.referencePoint {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Selected GPU", systemImage: "scope")
                        .font(.subheadline.bold())
                        .foregroundStyle(WorkshopTheme.accent)
                    Text(reference.gpu.mobile && reference.gpu.category == .workstation ? "Mobile workstation" : reference.gpu.category.title)
                        .font(.subheadline.bold()).foregroundStyle(.secondary)
                    Text(reference.gpu.name)
                        .font(.title2.bold())
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("\(reference.measurement.value.formatted(.number.precision(.fractionLength(1)))) \(viewModel.selectedStudy?.unit ?? "")")
                        .font(.title.bold().monospacedDigit())
                        .foregroundStyle(.primary)
                    Text(reference.measurement.estimated == true ? "Estimated result · dashed comparison line" : "Measured inputs · dashed comparison line")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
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
                        .symbolSize(result.id == viewModel.referencePointID ? 110 : 35)
                        .accessibilityLabel("\(result.gpu.name) \(result.measurement.context)")
                        .accessibilityValue("\(result.measurement.value.formatted()) \(viewModel.selectedStudy?.unit ?? "")")
                    }
                }
                .chartXScale(domain: -0.5...Double(max(1, viewModel.architectures.count)) - 0.5)
                .chartYScale(domain: 0...viewModel.chartMaximum)
                .chartForegroundStyleScale(domain: ["AMD", "NVIDIA", "INTEL"], range: [Color.red, .green, .blue])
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
                .chartYAxis { AxisMarks(position: .leading) }
                .chartYAxisLabel(viewModel.selectedStudy?.unit ?? "Score")
                .chartLegend(position: .bottom)
                .chartOverlay { proxy in
                    GeometryReader { geometry in
                        if let anchor = proxy.plotFrame {
                            let origin = geometry[anchor].origin
                            Rectangle().fill(.clear).contentShape(Rectangle())
                                .gesture(SpatialTapGesture().onEnded { tap in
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
                .frame(width: max(320, CGFloat(viewModel.architectures.count) * columnWidth + 50), height: 420)
                .padding(.top, 36)
            }
            Text("Tap a point or ranked result to select it. Nearby dots are spread sideways within their architecture; height still shows performance.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

private struct GPUResultListView: View {
    let viewModel: GPUComparisonViewModel

    var body: some View {
        DisclosureGroup("Ranked results (\(viewModel.plottedResults.count))") {
            LazyVStack(alignment: .leading, spacing: 8) {
                ForEach(viewModel.plottedResults) { point in
                    Button {
                        viewModel.selectPoint(point)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(point.gpu.name)
                                Spacer(minLength: 12)
                                Text("\(point.measurement.value.formatted(.number.precision(.fractionLength(1)))) \(viewModel.selectedStudy?.unit ?? "")")
                                    .bold().monospacedDigit()
                            }
                            if point.measurement.estimated == true {
                                Text("Estimated · not a measured benchmark").font(.caption.bold())
                            }
                            if !point.measurement.context.isEmpty {
                                Text(point.measurement.context).font(.caption).foregroundStyle(.secondary)
                            }
                            if let low = point.measurement.low {
                                Text("1% low: \(low.formatted()) FPS").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(point.gpu.id == viewModel.selectedGPU ? WorkshopTheme.accent.opacity(0.12) : Color.clear)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(point.gpu.id == viewModel.selectedGPU ? .isSelected : [])
                }
            }
        }
    }
}

struct GPUSelectionDetailView: View {
    let viewModel: GPUComparisonViewModel

    var body: some View {
        if let gpu = viewModel.selectedRecord {
            VStack(alignment: .leading, spacing: 8) {
                Text(gpu.name).font(.headline)
                Text(gpu.detail).font(.caption).foregroundStyle(.secondary)
                if gpu.aggregate == true {
                    Text("This is a median across tested configurations, not a result for an individual VRAM or laptop power variant.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if gpu.mobile {
                    Text("Laptop performance depends on configured power, cooling, and the tested system. Desktop results are never assigned to laptop variants.")
                        .font(.caption).foregroundStyle(.secondary)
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
                        }
                    }
                }
                if let url = URL(string: gpu.sourceURL) {
                    Link("GPU catalog source", destination: url).font(.caption)
                }
                if !viewModel.selectedGPUStudies.isEmpty {
                    DisclosureGroup("Available tests for this GPU") {
                        ForEach(viewModel.selectedGPUStudies) { study in
                            Button(study.title) { viewModel.selectStudy(study) }
                                .font(.caption)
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
                .font(.caption).foregroundStyle(.secondary)
            LazyVStack(alignment: .leading, spacing: 4) {
                ForEach(viewModel.catalogPage) { gpu in
                    Button {
                        viewModel.selectedGPU = gpu.id
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(gpu.name).font(.subheadline.bold())
                            Text(gpu.detail).font(.caption).foregroundStyle(.secondary)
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
