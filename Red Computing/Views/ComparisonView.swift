// Composes comparison panels and handles explicit requests to reveal the GPU section.

import SwiftUI
import Charts

struct ComparisonView: View {
    let viewModel: ComparisonViewModel
    let surfaceRequest: Int
    @State private var handledSurfaceRequest = 0
    private enum Anchor: Hashable { case controls }
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .body) private var chartHeight = 220
    @ScaledMetric(relativeTo: .body) private var chartWidth = 360

    var body: some View {
        @Bindable var viewModel = viewModel

        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    PageIntroView(eyebrow: "THE PERFORMANCE LAB", title: "An equal playing field.",
                              subtitle: "Compare like workloads. Understand the measurements and estimates.", icon: "chart.bar.xaxis")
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
                    .id(Anchor.controls)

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
                    if viewModel.kind == .gpu {
                        ArticleLinkView(article: .gpuComparisons)
                    }
                    ForEach(viewModel.parts) { part in
                        PartResourceView(part: part)
                    }
                }
                .padding(24)
                .frame(maxWidth: 850)
                .frame(maxWidth: .infinity)
            }
            .onChange(of: surfaceRequest, initial: true) { _, request in
                guard request != handledSurfaceRequest else { return }
                // Only an explicit surface intent scrolls. Native Back and ordinary
                // tab selection retain their reading position and comparison state.
                proxy.scrollTo(Anchor.controls, anchor: .top)
                handledSurfaceRequest = request
            }
        }
        .navigationTitle("Compare")
    }
}
