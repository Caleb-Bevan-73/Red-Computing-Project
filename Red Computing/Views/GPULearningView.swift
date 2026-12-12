// Presents GPU learning and catalog browsing without modifying the user's build workspace.
// Present GPU study context, source information, and catalog reading destinations.
// The content explains comparison evidence without turning an estimate into a measured result.

import SwiftUI

struct GPULearningView: View {
    // Retain this observable presentation model across SwiftUI body evaluations.
    @State private var viewModel = GPULearningViewModel()

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        // Let content scroll through the available viewport instead of assuming it fits on one screen.
        ScrollView {
            // Arrange these child views vertically; the declared alignment and spacing control their shared
            // layout.
            VStack(alignment: .leading, spacing: 20) {
                // Display native text; its value comes from this composition or the model values passed
                // into it.
                Text("Get to know GPU comparisons").font(.title.bold())
                LinkedGuideText("Think of these charts as a starting point. Comparisons are rough estimates of what you might experience, can contain errors, and may differ from your own findings. Circles represent measured inputs, normalized in the relative index. Diamonds represent estimates. Neither promises a particular result on your PC.")
                Text("Compare like with like").font(.headline)
                LinkedGuideText("Choose the same test, resolution, and rendering setting. A different game, driver, CPU, cooling system, or laptop power limit can change the order. A higher score in one test does not make a GPU faster at everything.")
                Text("The RX 6650 XT example").font(.headline)
                LinkedGuideText("The bundled 2022–2024 raster table puts the RX 6650 XT at 54.5 FPS and the RX 6600 XT at 52.2 FPS at 1440p. The current published table instead lists 38.0 and 40.7 FPS respectively. The app preserves both source results in separate suites. That difference is a reminder to look at the games and test conditions, not assume one universal order. We do not silently swap scores to fit an expected ranking.")
                Text("What each workload tells you").font(.headline)
                LinkedGuideText("Raw raster tests describe rendering without ray tracing or generated frames. Time Spy is a synthetic score, not FPS. Upscaling and generated frames can make motion look smoother, but the displayed FPS does not tell you input latency or image quality. Blender tests rendering, CAD tests specific application viewsets, and local AI depends on the model and software used. Try the workload closest to what you do.")
                Text("Filling in the gaps").font(.headline)
                LinkedGuideText("For GPUs released in 2014 or later, the raster chart can estimate missing results from measured peers of the same vendor and architecture. We use up to three nearby GPUs, scaling their game-suite results by compute throughput and memory bandwidth, with a penalty for lower memory capacity. These are assumptions—not new benchmarks. Turn off Include estimated results whenever you want measured data only.")
                LinkedGuideText("The model uses compute ratio to the power 0.6 and bandwidth ratio to the power 0.4, then weights closer peers more heavily. It caps an estimate at a measured peer whose compute, bandwidth, and memory capacity are all at least as high. Nominal clocks do not capture every laptop power setting, cooling limit, or workstation driver. Estimates can be especially unreliable for those GPUs. We leave results missing when there is no suitable peer; we do not estimate CAD, AI, Blender, or generated frames this way. Select a GPU in the catalog to inspect the assumptions for each estimate.")
                Text("One raster average").font(.headline)
                LinkedGuideText("The raster view combines available game-suite averages into one relative index. Within each suite and resolution we set the RTX 4060 to 100, then take the arithmetic mean of each GPU’s available normalized results. We never average raw FPS across different test suites. A GPU with one source shows that one normalized result; another may have several. Different game mixes, CPUs, drivers and dates still limit comparability. Suites have equal weight and may share games, so this is not an average of independent games.")
                LinkedGuideText("Measured inputs take precedence. Only GPUs without measured inputs use the labeled estimates. Older generations remain available through historical data and documented projections. The Arc A770/A750 comparison now uses a measured 17-game test against the B580; the earlier equal-efficiency cross-generation Intel assumption has been removed. Some projected scores use a vendor-wide resolution ratio when old tables lack higher-resolution results; these may be optimistic on low-memory GPUs.")
                Text("Why some GPUs are not rated").font(.headline)
                LinkedGuideText("Every catalog GPU matching your filters stays available under Not rated when we lack a comparable score. A raster estimate cannot establish Blender, CAD, local AI or generated-frame performance. In particular, an older GPU may not support a tested feature or software version. We do not give those GPUs invented workload scores.")
                Text("How upscaling started").font(.headline)
                LinkedGuideText("NVIDIA introduced DLSS with the RTX 20 series in 2018. AMD launched FSR 1 in June 2021 for games running on a broad range of existing hardware, including the Radeon RX 460, 470, and 480. Support depends on the game and the version of the technology; newer frame-generation features have different requirements.")
                if let url = URL(string: "https://www.nvidia.com/en-us/geforce/news/graphics-reinvented-new-technologies-in-rtx-graphics-cards/") { Link("DLSS origins", destination: url).frame(minHeight: 44, alignment: .leading) }
                if let url = URL(string: "https://www.amd.com/en/newsroom/press-releases/2021-6-22-with-amd-fidelityfx-super-resolution-amd-brings-h.html") { Link("FSR launch and original supported GPUs", destination: url).frame(minHeight: 44, alignment: .leading) }
                Text("Laptop and workstation GPUs on the gaming chart").font(.headline)
                LinkedGuideText("A laptop name does not imply desktop performance. Chip size, clocks, memory bandwidth, configured power and cooling all matter. The index uses the variant’s own available specifications, not a fixed laptop penalty. Some older mobile and professional GPUs need an adjacent-revision assumption (Maxwell to Maxwell 2.0, or GCN 1.0 to GCN 2.0). Those extra estimates are low confidence and have detailed provenance in the catalog. GPUs without enough information remain unrated.")
                LinkedGuideText("Workstation cards can play games. Their professional value can come from certified drivers, larger memory, reliability and application-specific optimizations—not a guaranteed higher score in every task. Select CAD, Blender or Local AI to see the available workload-specific measurements. We neither lower gaming scores just because a card is professional nor boost professional scores just because it has a workstation label.")
                if let url = URL(string: "https://www.nvidia.com/en-us/products/workstations/professional-laptops/") {
                    // Delegate activation of this destination to the URL-opening environment; showing the
                    // link alone does not fetch it.
                    Link("Professional GPU features and certifications", destination: url).frame(minHeight: 44, alignment: .leading)
                }
                Text("Explore the hardware").font(.headline)
                LinkedGuideText("The catalog includes named variants from 2008 onward for AMD and NVIDIA, and from the first Arc generation for Intel. Some GPUs have no result in a particular test—that means we don’t have a comparable measurement, not that the GPU has no performance. Model-family medians combine tested configurations and aren’t measurements of every memory or power variant.")
                LinkedGuideText("Desktop and Laptop filters cover consumer GPUs. Workstation includes both desktop and mobile professional GPUs; Laptop includes consumer laptop GPUs. Launch years can be approximate; entries with unknown years appear with the full year range. The catalog is not an exhaustive list of every partner board or laptop configuration.")
                // Use the shared typed guide route so educational links follow the caller’s existing
                // navigation context.
                GuideLink(destination: .gpuCatalog) { Label("Browse the GPU catalog", systemImage: "list.bullet") }
                    // Apply the chosen control appearance while the enclosing button or link retains its
                    // action.
                    .buttonStyle(.bordered)
                Text("Explore the tests and sources").font(.headline)
                LinkedGuideText("Open a test below to see how it was run. Different systems and software versions stay in separate tests so you can make a fairer comparison. Blender and local AI currently have a small measured sample; older and mobile hardware coverage varies.")
                if let error = viewModel.loadError { Text(error).foregroundStyle(WorkshopTheme.secondaryText) }
                // Build repeated child views from these values; the supplied identity lets SwiftUI
                // associate each child with its data.
                ForEach(viewModel.studies) { study in
                    DisclosureGroup(study.displayTitle) { GPUStudySourceView(study: study) }
                }
                Text("Credits & inspiration").font(.headline)
                LinkedGuideText("Our GPU comparisons were inspired by Tom’s Hardware’s GPU hierarchy. Published benchmark data is credited to Tom’s Hardware, SPEC, and Notebookcheck; estimated results are our own calculations and are not endorsed by those publishers.")
                if let url = URL(string: "https://www.tomshardware.com/reviews/gpu-hierarchy,4388.html") {
                    Link("Tom’s Hardware GPU hierarchy", destination: url).frame(minHeight: 44, alignment: .leading)
                }
                LinkedGuideText("Catalog and benchmark sources are bundled snapshots, not live updates. Catalog information comes from the RightNow GPU Database / TechPowerUp via dbgpu. Benchmarks come from Tom’s Hardware, SPEC, and Notebookcheck. Source attribution and available license notices are bundled with the app.")
                    .font(.caption).foregroundStyle(WorkshopTheme.secondaryText)
                DisclosureGroup("Data source and license notices") {
                    Text(viewModel.sourceNotice)
                        .font(.caption).textSelection(.enabled)
                        // Preserve the full vertical text measurement while still allowing horizontal
                        // wrapping.
                        .fixedSize(horizontal: false, vertical: true)
                }

            }
            // Inset this view at this point in the modifier chain; modifier order affects the resulting
            // layout.
            .padding(24)
            // Apply the declared size and alignment constraints at this point in the view’s modifier chain.
            .frame(maxWidth: 850, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        // Set the title exposed by the surrounding navigation container.
        .navigationTitle("Learn about GPUs")
    }
}

struct GPULearnCatalogView: View {
    // Retain this observable presentation model across SwiftUI body evaluations.
    @State private var viewModel = GPUComparisonViewModel()

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        // Create bindings to properties of the existing observable reference without creating another model
        // instance.
        @Bindable var viewModel = viewModel
        // Let content scroll through the available viewport instead of assuming it fits on one screen.
        ScrollView {
            // Arrange these child views vertically; the declared alignment and spacing control their shared
            // layout.
            VStack(alignment: .leading, spacing: 16) {
                // Display native text; its value comes from this composition or the model values passed
                // into it.
                Text("Explore GPU names, specifications, and available tests. Select an entry to learn more.")
                // Bind editable text to its source of truth so typing updates the owning presentation
                // state.
                TextField("Search GPUs", text: $viewModel.query).textFieldStyle(.roundedBorder)
                GPUSelectionDetailView(viewModel: viewModel)
                GPUCatalogListView(viewModel: viewModel)
            }
            // Inset this view at this point in the modifier chain; modifier order affects the resulting
            // layout.
            .padding(24)
        }
        // Set the title exposed by the surrounding navigation container.
        .navigationTitle("GPU catalog")
        // Synchronize when this view appears; appearance can happen more than once during navigation.
        .onAppear {
            viewModel.showLaptop = true
            viewModel.showWorkstation = true
        }
    }
}
