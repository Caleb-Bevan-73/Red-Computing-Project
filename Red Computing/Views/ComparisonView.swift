// Composes comparison panels and handles explicit requests to reveal retained controls.
// Switch between the existing CPU and GPU comparison surfaces.
// A surface request scrolls presentation back into view without replacing comparison selections.

import SwiftUI

struct ComparisonView: View {
    // Presentation model supplying this view with prepared state and user-action methods.
    let viewModel: ComparisonViewModel
    let surfaceRequest: Int
    // Last reveal request consumed by this view, preventing repeated scrolling.
    @State private var handledSurfaceRequest = 0
    private enum Anchor: Hashable { case controls }

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        // Create bindings to properties of the existing observable reference without creating another model
        // instance.
        @Bindable var viewModel = viewModel

        // Provide a proxy for scrolling to identified content; the reader itself does not create the
        // scrollable container.
        ScrollViewReader { proxy in
            // Let content scroll through the available viewport instead of assuming it fits on one screen.
            ScrollView {
                // Arrange these child views vertically; the declared alignment and spacing control their
                // shared layout.
                VStack(alignment: .leading, spacing: 24) {
                    PageIntroView(eyebrow: "THE PERFORMANCE LAB", title: "An equal playing field.",
                              subtitle: "Compare like workloads. Understand the measurements and estimates.", icon: "chart.bar.xaxis")
                    Menu {
                        Picker("Component type", selection: $viewModel.kind) {
                            // Build repeated child views from these values; the supplied identity lets
                            // SwiftUI associate each child with its data.
                            ForEach(viewModel.comparisonKinds) { kind in
                                // Display native text; its value comes from this composition or the model
                                // values passed into it.
                                Text(kind.rawValue).tag(kind)
                            }
                        }
                    } label: {
                        // Supply readable text and a symbol together; the surrounding label style controls
                        // their presentation.
                        Label("Component type: \(viewModel.kind.rawValue)", systemImage: "chevron.up.chevron.down")
                            // Preserve the full vertical text measurement while still allowing horizontal
                            // wrapping.
                            .fixedSize(horizontal: false, vertical: true)
                            // Apply the declared size and alignment constraints at this point in the view’s
                            // modifier chain.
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
                // Inset this view at this point in the modifier chain; modifier order affects the resulting
                // layout.
                .padding(24)
                .frame(maxWidth: 850)
                .frame(maxWidth: .infinity)
            }
            // Run the declared synchronization when this dependency changes; the layout continues to
            // describe current state.
            .onChange(of: surfaceRequest, initial: true) { _, request in
                guard request != handledSurfaceRequest else { return }
                // Only an explicit surface intent scrolls. Native Back and ordinary
                // tab selection retain their reading position and comparison state.
                proxy.scrollTo(Anchor.controls, anchor: .top)
                handledSurfaceRequest = request
            }
        }
        // Set the title exposed by the surrounding navigation container.
        .navigationTitle("Compare")
    }
}
