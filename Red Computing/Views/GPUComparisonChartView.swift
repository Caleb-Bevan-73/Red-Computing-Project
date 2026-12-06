import SwiftUI
import Charts

struct GPUComparisonChartView: View {
    @Bindable var viewModel: GPUComparisonViewModel
    @ScaledMetric(relativeTo: .body) private var chartHeight = 440
    @ScaledMetric(relativeTo: .body) private var chartWidth = 720

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("GPU benchmarks hierarchy").font(.title2.bold())
                .accessibilityAddTraits(.isHeader)
            if viewModel.benchmarks.isEmpty {
                ContentUnavailableView("No GPU benchmarks available", systemImage: "chart.bar.xaxis",
                                       description: Text("There are no bundled GPU results to compare."))
            } else {
                Text("Raster gaming · 2026").font(.headline).foregroundStyle(WorkshopTheme.secondaryText)
                Menu {
                    Picker("Resolution", selection: $viewModel.resolution) {
                        ForEach(GPUResolution.allCases) { resolution in
                            Text(resolution.rawValue).tag(resolution)
                        }
                    }
                } label: {
                    Label("Resolution: \(viewModel.resolution.rawValue)", systemImage: "chevron.up.chevron.down")
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }

                Text("Native resolution · Higher FPS is better").font(.subheadline)
                Menu {
                    Picker("Highlight GPU", selection: $viewModel.selectedGPU) {
                        if viewModel.benchmarks.isEmpty {
                            Text("No benchmarks available").tag("")
                        }
                        ForEach(viewModel.benchmarks) { result in
                            Text(result.id).tag(result.id)
                        }
                    }
                } label: {
                    Label("Highlight GPU: \(viewModel.selectedGPU)", systemImage: "chevron.up.chevron.down")
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .disabled(viewModel.benchmarks.isEmpty)

                if let selected = viewModel.selectedBenchmark {
                    Text("Highlighted: \(selected.id), \(viewModel.resolution.rawValue), \(selected.fps(at: viewModel.resolution).formatted(.number.precision(.fractionLength(1)))) FPS")
                        .font(.subheadline)
                        .accessibilityElement(children: .combine)
                }

                // Keep architecture columns readable on narrow windows.
                ScrollView(.horizontal) {
                    Chart(viewModel.benchmarks) { result in
                        PointMark(
                            x: .value("Architecture", result.architecture),
                            y: .value("Frames per second", result.fps(at: viewModel.resolution))
                        )
                        .foregroundStyle(by: .value("Architecture", result.architecture))
                        .symbolSize(result.id == viewModel.selectedGPU ? 130 : 35)
                        .annotation(position: .top, alignment: .center) {
                            if result.id == viewModel.selectedGPU {
                                VStack(spacing: 2) {
                                    Text(result.id).bold()
                                    Text("\(result.fps(at: viewModel.resolution).formatted(.number.precision(.fractionLength(1)))) FPS")
                                }
                                .font(.caption)
                                .padding(6)
                                .foregroundStyle(.primary)
                                // Keep the label opaque and readable over every chart mark.
                                .background(WorkshopTheme.cardBackground, in: RoundedRectangle(cornerRadius: 6))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 6)
                                        .strokeBorder(WorkshopTheme.secondaryText, lineWidth: 1)
                                }
                            }
                        }
                        .accessibilityLabel(result.id)
                        .accessibilityValue("\(viewModel.resolution.rawValue), \(result.fps(at: viewModel.resolution).formatted(.number.precision(.fractionLength(1)))) frames per second")
                    }
                    .chartXScale(domain: viewModel.architectures)
                    .chartYScale(domain: 0...240)
                    .chartForegroundStyleScale(
                        domain: viewModel.architectures,
                        range: WorkshopTheme.chartColors
                    )
                    .chartYAxis {
                        AxisMarks(position: .leading, values: .stride(by: 20)) {
                            AxisGridLine()
                            AxisValueLabel().foregroundStyle(WorkshopTheme.secondaryText)
                        }
                    }
                    .chartXAxis {
                        AxisMarks {
                            AxisGridLine()
                            AxisTick()
                            AxisValueLabel().foregroundStyle(WorkshopTheme.secondaryText)
                        }
                    }
                    .chartYAxisLabel {
                        Text("Frames per second").foregroundStyle(WorkshopTheme.secondaryText)
                    }
                    .chartLegend(.hidden)
                    .accessibilityIdentifier("completeGPUChart")
                    .frame(minWidth: chartWidth)
                    .frame(height: chartHeight)
                    .padding(.top, 8)
                }
                Text("Choose a GPU to show its label. Scroll horizontally to see every architecture.")
                    .font(.caption).foregroundStyle(WorkshopTheme.secondaryText)

                GPUBenchmarkSourceView()
                GPURankingSearchView(viewModel: viewModel)
            }
        }
        .workshopCard()
    }
}


private struct GPURankingSearchView: View {
    @Bindable var viewModel: GPUComparisonViewModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Divider()
            Text("\(viewModel.resolution.rawValue) rankings").font(.headline)
                .accessibilityAddTraits(.isHeader)
            ScopedSearchField(title: "Search GPU rankings", placeholder: "GPU model or architecture",
                              identifier: "gpuSearchField", query: $viewModel.query)
            Text("Search and filters affect the ranking list only. The complete chart stays visible. Benchmark highlights do not select editor products.")
                .font(.subheadline).foregroundStyle(WorkshopTheme.secondaryText)
            Text("Results: \(viewModel.filteredResults.count) of \(viewModel.benchmarks.count) GPUs · FPS order")
                .font(.caption).accessibilityIdentifier("gpuSearchCount")
            FilterBarView(filters: viewModel.filters, scope: String(localized: "GPU benchmark rankings"), identifier: "gpuFilters",
                          resultCount: viewModel.filteredResults.count, totalCount: viewModel.benchmarks.count)
            Text("Minimum FPS uses this resolution's bundled benchmark suite, not an estimate for an arbitrary game or build.")
                .font(.subheadline).foregroundStyle(WorkshopTheme.secondaryText)
            if viewModel.highlightIsHidden {
                Text("Highlighted GPU hidden by search or filters: \(viewModel.selectedGPU). The chart highlight is unchanged.")
                    .accessibilityIdentifier("hiddenGPUHighlight")
                Button("Clear Search and Filters to show highlighted GPU") { viewModel.query = ""; viewModel.filters.reset() }
                    .buttonStyle(WorkshopButtonStyle())
            } else if viewModel.selectedBenchmark == nil && !viewModel.selectedGPU.isEmpty {
                Text("The highlighted GPU is unavailable in the current benchmark dataset.")
            }
            if viewModel.textMatchCount == 0 {
                Text("No GPU rankings match the text. Search a model or architecture, or clear search.")
            } else if viewModel.filteredResults.isEmpty {
                Text("Text matches are excluded by active filters. Reset Filters or change the minimum benchmark FPS.")
            }
            LazyVStack(spacing: 0) {
                ForEach(viewModel.filteredResults) { result in
                    Button {
                        viewModel.selectedGPU = result.id
                    } label: {
                        let layout = dynamicTypeSize.isAccessibilitySize
                            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                            : AnyLayout(HStackLayout(spacing: 12))
                        layout {
                            Text(result.id)
                                .fixedSize(horizontal: false, vertical: true)
                            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
                            Text("\(result.fps(at: viewModel.resolution).formatted(.number.precision(.fractionLength(1)))) FPS")
                                .monospacedDigit().bold()
                            if result.id == viewModel.selectedGPU {
                                Label("Selected", systemImage: "checkmark.circle.fill")
                            }
                        }
                        .font(.subheadline)
                        .padding(10)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .background(viewModel.selectedGPU == result.id ? WorkshopTheme.accent.opacity(0.12) : Color.clear)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(result.id)")
                    .accessibilityValue("\(viewModel.resolution.rawValue), \(result.fps(at: viewModel.resolution).formatted(.number.precision(.fractionLength(1)))) frames per second")
                    .accessibilityHint("Highlights this GPU in the chart.")
                    .accessibilityAddTraits(viewModel.selectedGPU == result.id ? .isSelected : [])
                }
            }
        }
        .onChange(of: locale.identifier, initial: true) { viewModel.updateLocale(locale) }
    }
}

private struct GPUBenchmarkSourceView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Tom’s Hardware · June 24, 2026 snapshot")
                .font(.subheadline.bold())
            Text("Geometric mean across 11 raster games on a Ryzen 7 9800X3D. High/Ultra settings vary by game. Ray tracing, upscaling, and frame generation are off.")
            Text("Values follow the published rasterization table; some chart-image values differ. Retrieved November 6, 2026. This snapshot does not update automatically.")
            if let url = URL(string: "https://www.tomshardware.com/reviews/gpu-hierarchy,4388.html") {
                Link(destination: url) {
                    Label("View source and testing details", systemImage: "arrow.up.right.square")
                        .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                }
                .foregroundStyle(WorkshopTheme.accent)
            }
        }
        .font(.caption)
        .foregroundStyle(WorkshopTheme.secondaryText)
    }
}
