// Composes comparison panels and handles explicit requests to reveal retained controls.

import SwiftUI

struct ComparisonView: View {
    let viewModel: ComparisonViewModel
    let surfaceRequest: Int
    @State private var handledSurfaceRequest = 0
    private enum Anchor: Hashable { case controls }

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
                        CPUComparisonChartView(viewModel: viewModel.cpuComparison)
                    }
                    ArticleLinkView(article: .raster)
                    if !viewModel.parts.isEmpty {
                        Text("Highlighted component notes").font(.title2.bold())
                            .accessibilityAddTraits(.isHeader)
                    }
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
