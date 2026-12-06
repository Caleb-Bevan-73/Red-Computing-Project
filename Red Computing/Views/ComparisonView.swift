import SwiftUI
import Charts

struct ComparisonView: View {
    @State private var viewModel = ComparisonViewModel()
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .body) private var chartHeight = 220
    @ScaledMetric(relativeTo: .body) private var chartWidth = 360

    var body: some View {
        @Bindable var viewModel = viewModel

        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                PageIntroView(eyebrow: "THE PERFORMANCE LAB", title: "An equal playing field.",
                          subtitle: "Native rendering first. Technology features explained separately.", icon: "chart.bar.xaxis")
                Menu {
                    Picker("Component type", selection: $viewModel.kind) {
                        ForEach(viewModel.comparisonKinds) { kind in
                            Text(kind.rawValue).tag(kind)
                        }
                    }
                } label: {
                    Label("Component type: \(viewModel.kind.rawValue)", systemImage: "chevron.up.chevron.down")
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }


                if viewModel.kind == .gpu {
                    GPUComparisonChartView(viewModel: viewModel.gpuComparison)
                } else {
                    VStack(alignment: .leading, spacing: 18) {
                        Text("CPU gaming performance")
                            .font(.title2.bold())
                            .accessibilityAddTraits(.isHeader)
                        Label("Illustrative data · Not measured benchmarks", systemImage: "info.circle")
                            .font(.subheadline.bold())
                            .foregroundStyle(WorkshopTheme.accent)
                        ScrollView(.horizontal) {
                            Chart(viewModel.cpuDemoResults) { result in
                                BarMark(x: .value("Sample index", result.score), y: .value("Example component", result.id))
                                    .foregroundStyle(WorkshopTheme.accent)
                                    .cornerRadius(5)
                                    .annotation(position: .trailing) {
                                        Text(result.score.formatted()).font(.caption.monospacedDigit())
                                    }
                            }
                            .chartXScale(domain: 0...115)
                            .chartXAxis {
                                AxisMarks {
                                    AxisGridLine()
                                    AxisTick()
                                    AxisValueLabel().foregroundStyle(WorkshopTheme.secondaryText)
                                }
                            }
                            .chartYAxis {
                                AxisMarks(position: .leading) {
                                    AxisGridLine()
                                    AxisTick()
                                    AxisValueLabel().foregroundStyle(WorkshopTheme.secondaryText)
                                }
                            }
                            .chartXAxisLabel {
                                Text("Illustrative relative index").foregroundStyle(WorkshopTheme.secondaryText)
                            }
                            .frame(width: chartWidth, height: chartHeight)
                        }
                        // Readable values remain available alongside the native chart at AX sizes.
                        if dynamicTypeSize.isAccessibilitySize {
                            ForEach(viewModel.cpuDemoResults) { result in
                                Text("\(result.id): \(result.score), illustrative relative index")
                            }
                        }
                        Text("Fictional components demonstrate the chart layout. No test suite, resolution, or measured FPS is attached; these values must not guide a purchase.")
                            .font(.caption).foregroundStyle(WorkshopTheme.secondaryText)
                        Divider()
                        Text("Benchmark standard").font(.headline)
                            .accessibilityAddTraits(.isHeader)
                        Text("Native resolution • Ray tracing off • Upscaling off • Frame generation off")
                            .font(.subheadline)
                        Text("CPU comparisons will use a fixed GPU and matching game settings to measure processor impact on frame delivery.")
                            .font(.subheadline).foregroundStyle(WorkshopTheme.secondaryText)
                    }
                    .workshopCard()
                }
                ArticleLinkView(article: .raster)
                Text("Component technology notes").font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                ForEach(viewModel.parts) { part in
                    PartResourceView(part: part)
                }
            }
            .padding(24)
            .frame(maxWidth: 850)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Compare")
    }
}
