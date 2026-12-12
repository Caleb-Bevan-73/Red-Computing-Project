// Authored learning content. Stable IDs keep saved routes valid as the library grows.
// Hold the expanded educational library and the aliases used to discover its topics.
// These are bundled content strings; changing a comment must never rewrite article wording.

import Foundation

extension GuideArticle {
    // Article IDs are navigation/link keys, independent of titles and topic order.
    // Keep them stable when editing prose so existing glossary destinations still resolve.
    static let expandedLibrary: [GuideArticle] = [
        // Canonical reading entry buy-new: keep this ID stable for internal destinations while editing its
        // display content.
        GuideArticle(
            id: "buy-new", title: "Buying new: where your money goes", category: "Buying parts new",
            icon: "book.closed", summary: "Warranty, returns, and total platform cost.",
            body: """
                New parts usually offer clearer return options and manufacturer warranties, subject to seller and regional terms. Compare the full delivered price, not just a discount percentage. Include the motherboard, RAM, cooler, power supply, and any adapters in the budget. A cheap CPU can require an expensive platform change.
                
                We strongly recommend checking Micro Center if you can reach a store. In particular, start with its CPU, motherboard, and RAM bundles: they can be excellent new-part deals. Compare the exact included models with buying separately, check local stock and pickup requirements, and count travel costs. A bundle is only a good deal if it fits your needs; the lowest advertised price is not a promise of availability or the best price everywhere.
                
                Check compatibility before ordering and save receipts and packaging until testing is complete. Open-box and refurbished items have their own condition, warranty, and return terms. Compare them with both new and used alternatives.
                """,
            source: "https://www.microcenter.com/site/content/bundle-and-save.aspx", sourceTitle: "Micro Center bundle deals",
            subsection: "Shop smarter"),
        // Canonical reading entry buy-used: keep this ID stable for internal destinations while editing its
        // display content.
        GuideArticle(
            id: "buy-used", title: "Buying used: value and tradeoffs", category: "Buying parts used",
            icon: "book.closed", summary: "Decide where used hardware makes sense.",
            body: """
                Used hardware can stretch a budget dramatically, especially a CPU, GPU, RAM kit, or case. You accept more uncertainty about condition, remaining life, support, and returns. A good used part must fit your motherboard, case, power supply, and software requirements just as a new part must.
                
                We strongly recommend looking on Facebook Marketplace if you somewhat know what you are doing and can identify and test hardware. Exceptionally good local deals can appear, particularly on complete systems and bundles. Availability and value vary; verify the exact parts instead of trusting a headline or a seller’s performance claims. Bring an experienced helper if needed.
                
                Pay less when you accept more risk. Inspect socket pins, connectors, corrosion, fan noise, and evidence of repairs. Ask for a demonstration under sustained load and watch temperatures, artifacts, crashes, and storage health. A screenshot alone does not establish working condition. Unknown power supplies and aging liquid coolers may be poor places to save money.
                """,
            source: "https://www.meta.com/safety/scam-protection-center/marketplace-trust-safety/", sourceTitle: "Meta Marketplace safety guidance",
            subsection: "Value and pricing"),
        // Canonical reading entry sold-listings: keep this ID stable for internal destinations while
        // editing its display content.
        GuideArticle(
            id: "sold-listings", title: "Find market value with sold listings", category: "Buying parts used",
            icon: "book.closed", summary: "Use completed sales, not optimistic asking prices.",
            body: """
                Most components have a typical market value for a particular model, condition, region, and date. Before buying, search eBay for the exact model and enable Sold Items. Completed listings can include unsold items, so make sure you are looking at actual sales.
                
                Collect several recent comparable working examples. Include shipping, note condition and included accessories, and exclude broken parts, empty boxes, bundles, and unrelated variants. Calculate an average and also check the median: a few unusual sales can pull an average away from a typical price. Small samples are uncertain. Accepted Best Offer prices can be hidden in ordinary results; eBay Product Research may show more detail.
                
                Use that range as a negotiation reference for Facebook Marketplace, allowing for local supply, testing access, travel, and weaker return options. Asking prices are not evidence that buyers actually pay that amount. There is no permanent fair price; check again when you are ready to buy.
                """,
            source: "https://www.ebay.com/help/selling/selling-tools/product-research?id=4853", sourceTitle: "eBay Product Research",
            subsection: "Value and pricing"),
        // Canonical reading entry used-checklist: keep this ID stable for internal destinations while
        // editing its display content.
        GuideArticle(
            id: "used-checklist", title: "Inspect, test, then pay", category: "Buying parts used",
            icon: "book.closed", summary: "A practical local-purchase checklist.",
            body: """
                Confirm model numbers and ask what is included before traveling. Meet in a suitable public location; arrange any powered testing safely in advance. Keep communication on the platform, avoid deposits to strangers, and never give out login codes. Local person-to-person purchases may not have purchase protection; check the actual payment and platform terms.
                
                For a GPU, check display outputs, fan operation, temperatures, and a sustained game or benchmark for artifacts and crashes. For a CPU and motherboard, inspect the socket and pins with power disconnected, then verify detection and stable load tests. For RAM, run a memory test; for storage, check reported health and a read/write test without destroying the seller’s data. Test monitors with solid-color images, moving content, and the intended ports.
                
                Walk away if testing is refused, identifiers do not match, or the seller pressures you. Passing a short test reduces uncertainty but cannot guarantee future reliability. Agree on included cables and any return arrangement before paying.
                """,
            source: "https://www.meta.com/safety/scam-protection-center/marketplace-trust-safety/", sourceTitle: "Meta Marketplace safety guidance",
            subsection: "Inspect and test"),
        // Canonical reading entry cpu-basics: keep this ID stable for internal destinations while editing
        // its display content.
        GuideArticle(
            id: "cpu-basics", title: "CPU: the processor", category: "CPUs",
            icon: "book.closed", summary: "Game logic, responsiveness, and compute work.",
            body: """
                The CPU runs program instructions, game simulation, and many background tasks. A faster CPU can improve high-refresh gaming when the CPU limits frame delivery, speed up code compilation, and reduce CPU rendering or software-encoding time. It may barely change a GPU-limited game or an export already handled by a hardware encoder.
                
                More cores help applications that can divide their work. Strong single-thread performance matters for many interactive tasks. Clock speed alone cannot compare different architectures, and a high core count does not guarantee the best gaming experience. Cache, memory latency, cooling, and power limits matter too.
                
                Check socket, chipset, BIOS support, memory generation, cooler mounting, and power requirements before upgrading. A laptop processor usually cannot be swapped like a desktop processor. Use the CPU comparison catalog to investigate AMD and Intel models; its gaming and raw compute scores describe different workloads.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Understand and choose"),
        // Canonical reading entry cpu-compatibility: keep this ID stable for internal destinations while
        // editing its display content.
        GuideArticle(
            id: "cpu-compatibility", title: "CPU compatibility and upgrade paths", category: "CPUs",
            icon: "book.closed", summary: "A matching socket is only the first check.",
            body: """
                Find the exact motherboard model and revision, then check its CPU support list and minimum BIOS version. The same socket name can span unsupported generations or power requirements. Update firmware using the board maker’s supported procedure before removing an older supported CPU if required.
                
                Confirm RAM support and cooler mounting hardware. Some processors lack an integrated GPU, so motherboard display outputs may not work without a supported processor. Budget for a GPU if needed. Moving between desktop platforms can require a new motherboard and RAM as well as the CPU.
                
                A faster processor improves the jobs that currently wait on it. Check CPU-limited frame times, compile times, or rendering times before buying; a platform upgrade is not automatically the best use of the budget.
                """,
            source: "https://www.intel.com/content/www/us/en/support/articles/000092149/processors.html", sourceTitle: "Intel processor compatibility",
            subsection: "Compatibility"),
        // Canonical reading entry cpu-comparisons: keep this ID stable for internal destinations while
        // editing its display content.
        GuideArticle(
            id: "cpu-comparisons", title: "CPU catalog & understanding comparisons", category: "CPUs",
            icon: "book.closed", summary: "AMD and Intel, 2008–2026: sources and estimates.",
            body: """
                The offline SQLite catalog contains AMD and Intel CPU records extracted from Wikipedia tables, covering releases from 2008 through the verified 2026 snapshot. It is a curated import, not a promise of every SKU. Specifications and launch dates can contain source errors; check the exact product before buying.
                
                Gaming studies report processor impact with the publisher’s controlled GPU and game suite. Raw compute includes separate single-thread and multi-thread application studies. Neither is a universal speed rating. A gaming score is not a CPU’s own rasterization performance; application results do not predict every workload.
                
                Measured inputs retain the publisher’s study and normalized index. Estimates use interpolation between measured peers within the same vendor, processor family and category, with identical recorded core/thread counts, cache specifications and X3D class. Gaming and single-thread estimates use boost clock; multi-thread estimates use base clock. Exact-coordinate ties and ambiguous bounds remain unrated. The method and anchors are shown for each estimate. A proxy based on clock speed cannot capture all software, power, or memory behavior. These are rough estimates, not measured FPS or confidence intervals.
                
                Different studies remain separate: a score of 100 is that study’s reference, not a bridge across dates or workloads. We do not extrapolate outside the available anchor range or invent scores for unsupported old or mobile models. Unrated means insufficient comparable data. Turn off estimates to see measured inputs only.
                """,
            source: "https://en.wikipedia.org/wiki/List_of_Intel_processors", sourceTitle: "Wikipedia CPU lists",
            subsection: "Benchmarks"),
        // Canonical reading entry ram-basics: keep this ID stable for internal destinations while editing
        // its display content.
        GuideArticle(
            id: "ram-basics", title: "RAM: working memory", category: "RAM",
            icon: "book.closed", summary: "Capacity first, then bandwidth and latency.",
            body: """
                RAM holds active programs and data. Enough capacity prevents heavy paging to storage when multitasking, editing large photos or video, running virtual machines, or working on large projects. Adding unused capacity does not automatically raise FPS.
                
                Faster memory and lower latency can help some CPU-limited games and integrated GPU workloads. The gain depends on the processor and application. Capacity is measured in GB, transfer rate in MT/s, and timing values such as CAS latency in cycles; compare complete kits rather than one number.
                
                Buy the DDR generation, module format, capacity, and configuration supported by the CPU and motherboard. Desktop DIMM and laptop SO-DIMM modules are different. DDR4 and DDR5 are not interchangeable. Prefer a matched kit and follow the manual’s recommended slots; check stability before enabling optional memory profiles.
                """,
            source: "https://www.kingston.com/en/blog/pc-performance/ddr-memory-generation-differences", sourceTitle: "Kingston memory generations",
            subsection: "Understand and choose"),
        // Canonical reading entry ram-compatibility: keep this ID stable for internal destinations while
        // editing its display content.
        GuideArticle(
            id: "ram-compatibility", title: "RAM kits, channels, and profiles", category: "RAM",
            icon: "book.closed", summary: "Avoid mixing assumptions with guaranteed support.",
            body: """
                Check maximum capacity, supported module sizes, slot population, and the motherboard’s QVL for the exact memory kit. A QVL lists tested combinations, not every kit that could work. Filling all slots can reduce stable memory speed.
                
                Dual-channel memory can improve bandwidth when installed in the correct slots. DDR5’s internal subchannels do not eliminate platform channel and population requirements. Mixing kits, even with the same retail name, is not guaranteed to work at their advertised speed.
                
                XMP and EXPO are optional memory profiles and can be overclocking. Support depends on the CPU, motherboard, firmware, and kit; run stability tests and return to supported defaults if needed. Higher transfer rates may help an integrated GPU or some games more than ordinary office work.
                """,
            source: "https://www.kingston.com/en/blog/pc-performance/ddr-memory-generation-differences", sourceTitle: "Kingston memory compatibility",
            subsection: "Compatibility"),
        // Canonical reading entry gpu-basics: keep this ID stable for internal destinations while editing
        // its display content.
        GuideArticle(
            id: "gpu-basics", title: "GPU: graphics and parallel work", category: "GPUs",
            icon: "book.closed", summary: "Match graphics hardware to your actual applications.",
            body: """
                A GPU draws images and performs supported parallel computations. Upgrading can improve GPU-limited gaming, GPU rendering, supported video effects, and local AI workloads. It may not help CPU-limited games, CPU rendering, or applications that do not support the card’s software backend.
                
                VRAM capacity determines how much scene, texture, or model data fits locally. Running out can cause stutter, reduced quality, or failed jobs. More VRAM alone does not make a GPU faster. Check measured results for your application, game settings, resolution, and feature requirements.
                
                Confirm case length, thickness, power connectors, power-supply capacity, and monitor ports. Laptop and desktop products sharing a name can have very different power limits and performance. For professional work, check application certification, drivers, and supported compute features.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Understand and choose"),
        // Canonical reading entry gpu-compatibility: keep this ID stable for internal destinations while
        // editing its display content.
        GuideArticle(
            id: "gpu-compatibility", title: "GPU fit, power, and display connections", category: "GPUs",
            icon: "book.closed", summary: "Check the exact board and complete system.",
            body: """
                Check GPU length, slot thickness, connector clearance, and space taken by radiators in the case. Read the exact card’s power-supply and cable requirements. Insert power connectors fully and follow the maker’s cable-bend guidance. Never mix modular PSU cables without verified compatibility.
                
                A compatible PCIe slot does not promise maximum performance: slot wiring, PCIe generation, and shared lanes matter. Older firmware, power supplies, and proprietary prebuilt cases can add restrictions. Check monitor ports and cable bandwidth for the resolution and refresh rate you intend to use.
                
                A stronger GPU can raise graphics quality and frame rates when graphics work is the limit. It does not fix network latency, insufficient RAM, thermal throttling, or a CPU bottleneck.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Compatibility"),
        // Canonical reading entry case-basics: keep this ID stable for internal destinations while editing
        // its display content.
        GuideArticle(
            id: "case-basics", title: "Case: fit, airflow, and access", category: "Cases",
            icon: "book.closed", summary: "Protect the build and let it breathe.",
            body: """
                The case holds components and directs airflow. A better case can reduce temperatures and noise, improve maintenance access, and let existing parts sustain performance when thermal throttling was the limit. An attractive enclosure alone does not add FPS.
                
                Check supported motherboard form factors: ATX, microATX, and Mini-ITX. A smaller board often fits a larger standard case, but always check the supported mounts. Large boards may not fit small cases. E-ATX dimensions vary, so use measurements rather than the label alone.
                
                Check GPU length and thickness, CPU cooler height, radiator positions, power-supply format, drive mounts, and front-panel connectors. Install motherboard standoffs only where they match board mounting holes. Leave room for cable routing and unobstructed fan intakes.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Understand and choose"),
        // Canonical reading entry cooling: keep this ID stable for internal destinations while editing its
        // display content.
        GuideArticle(
            id: "cooling", title: "Cooling, noise, and sustained performance", category: "Cases",
            icon: "book.closed", summary: "Move heat out without creating new problems.",
            body: """
                A CPU cooler transfers heat to air or a liquid loop; case fans move warm air out of the enclosure. Better cooling can sustain clocks during long renders, compiles, or games if temperatures were limiting performance. Once adequate, a larger cooler may mainly reduce noise.
                
                Check socket mounting hardware, case height, RAM clearance, and radiator fit with the GPU installed. Follow the cooler’s installation instructions, remove protective film from the contact surface, apply thermal paste as directed, and connect fans or pumps to the recommended headers.
                
                Clean filters and check temperatures under sustained real workloads. Do not assume more fans always means better cooling; airflow path, fan curves, and obstructions matter. Never open a power supply to clean or repair it.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Cooling and assembly"),
        // Canonical reading entry motherboard-basics: keep this ID stable for internal destinations while
        // editing its display content.
        GuideArticle(
            id: "motherboard-basics", title: "Motherboard: the platform", category: "Motherboards",
            icon: "book.closed", summary: "Connections, support, and expansion.",
            body: """
                The motherboard connects the CPU, RAM, GPU, storage, and peripherals. A better board can add usable ports, expansion lanes, networking, power delivery, or upgrade support. It usually does not make the same properly configured CPU or GPU substantially faster by itself.
                
                Check the exact CPU support list, BIOS version, memory generation, and case form factor. Confirm power connectors, cooler mounting, front USB headers, and display support. Motherboard display outputs depend on a supported integrated GPU.
                
                Read the lane-sharing tables before filling M.2 and PCIe slots: installing one device can disable or reduce another. Choose the connections you need rather than buying a chipset name alone. Wi-Fi antennas and wired networking speeds also vary by model.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Understand and choose"),
        // Canonical reading entry motherboard-sizes: keep this ID stable for internal destinations while
        // editing its display content.
        GuideArticle(
            id: "motherboard-sizes", title: "ATX, microATX, and Mini-ITX", category: "Motherboards",
            icon: "book.closed", summary: "Match board dimensions to the case.",
            body: """
                ATX, microATX, and Mini-ITX describe motherboard form factors. Check the case’s supported formats and actual board dimensions, including any E-ATX board whose width is not uniform across products.
                
                Small boards may have fewer expansion slots, memory slots, or headers. A small case can also require a smaller power supply, low-profile cooler, or shorter GPU. Confirm all of these together; a board that fits does not prove the complete build fits.
                
                Size alone does not determine computing performance. A compact motherboard can run fast hardware, but restricted cooling, power delivery, expansion, or cable clearance can limit the configuration you can use.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Compatibility"),
        // Canonical reading entry peripherals: keep this ID stable for internal destinations while editing
        // its display content.
        GuideArticle(
            id: "peripherals", title: "Peripherals: match the way you work", category: "Peripherals and displays",
            icon: "book.closed", summary: "Monitors, keyboards, mice, audio, and connections.",
            body: """
                Peripherals include the devices you interact with: monitor, keyboard, mouse, headset, microphone, webcam, and external storage. Better input devices can improve comfort and precision; a good microphone improves calls. These changes do not increase CPU or GPU benchmark scores.
                
                Check USB ports, wireless receiver availability, audio connections, operating-system support, and desk ergonomics. USB-C names the connector, not a guaranteed speed or display capability. Docks may share bandwidth or need power and driver support.
                
                For a monitor, match resolution, refresh rate, panel behavior, ports, and cable capability to your GPU. Test wake behavior, text clarity, stand adjustment, and the return policy. Spend on the features your games or applications actually use.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Peripherals"),
        // Canonical reading entry monitor-buying: keep this ID stable for internal destinations while
        // editing its display content.
        GuideArticle(
            id: "monitor-buying", title: "Buying a monitor", category: "Peripherals and displays",
            icon: "book.closed", summary: "Resolution, motion, text, and real room conditions.",
            body: """
                Start with screen size, viewing distance, resolution, and intended work. More pixels give workspace and detail but demand more GPU rendering work in games. Higher refresh rate can improve motion and interaction when the system delivers frames consistently.
                
                Compare tested response times, input latency, adaptive sync behavior, brightness, contrast, viewing angles, text clarity, and color accuracy. A response-time claim on a box does not describe all transitions. HDR labels and peak brightness alone do not guarantee convincing HDR.
                
                Check DisplayPort or HDMI bandwidth at your desired resolution, refresh rate, bit depth, and HDR settings. Compression or reduced chroma may be needed for some modes. Try the screen in your lighting and inspect the warranty and return policy. Used displays need checks for dead pixels, burn-in, uniformity, all ports, and the stand.
                """,
            source: "https://www.dell.com/en-us/lp/monitors", sourceTitle: "Dell monitor information",
            subsection: "Choose a display"),
        // Canonical reading entry ips: keep this ID stable for internal destinations while editing its
        // display content.
        GuideArticle(
            id: "ips", title: "IPS panels", category: "Peripherals and displays",
            icon: "book.closed", summary: "Wide viewing angles and versatile color work.",
            body: """
                IPS is an LCD panel technology. It commonly offers wide viewing angles and consistent color, making it useful for mixed work and creative applications. IPS glow and limited native contrast can be visible in dark rooms. Implementation varies widely.
                
                A fast IPS monitor can work well for gaming, while a calibrated model may suit photo work. Check measured response times, overshoot, color coverage, and accuracy instead of assuming every IPS screen performs alike.
                
                IPS describes the LCD panel, while Mini LED describes a possible backlight. An IPS Mini LED monitor is therefore possible. Check the actual product’s ports, resolution, refresh rate, and local dimming behavior.
                """,
            source: "https://www.dell.com/en-us/shopping/monitor-features", sourceTitle: "Dell display technologies",
            subsection: "Panel types"),
        // Canonical reading entry va: keep this ID stable for internal destinations while editing its
        // display content.
        GuideArticle(
            id: "va", title: "VA panels", category: "Peripherals and displays",
            icon: "book.closed", summary: "Strong LCD contrast with model-specific motion.",
            body: """
                VA is an LCD panel technology often chosen for deeper native blacks than typical IPS or TN screens. It can be attractive for dark-room video and games. Viewing angles and color consistency vary.
                
                Some VA panels have slow dark transitions that produce visible smearing. Others are much faster. Read tests at the refresh rates and adaptive sync range you will actually use; the panel label alone does not tell you motion quality.
                
                VA can be combined with Mini LED local dimming. Compare black-level detail, blooming, text appearance, ports, and the return policy before buying.
                """,
            source: "https://www.dell.com/en-us/shopping/monitor-features", sourceTitle: "Dell display technologies",
            subsection: "Panel types"),
        // Canonical reading entry tn: keep this ID stable for internal destinations while editing its
        // display content.
        GuideArticle(
            id: "tn", title: "TN panels", category: "Peripherals and displays",
            icon: "book.closed", summary: "Speed-focused options with viewing-angle tradeoffs.",
            body: """
                TN is an LCD technology used in some budget and very high-refresh competitive displays. Particular models can prioritize rapid transitions and clear motion. Viewing angles and color consistency are often more limited than IPS.
                
                For competitive gaming, compare actual input latency, response times, overshoot, and strobing behavior. For photo work or shared viewing, check whether the viewing-angle tradeoffs suit you.
                
                Modern IPS and OLED options can also be very fast. Choose the tested monitor, its connections, and its supported modes rather than treating TN as automatically fastest.
                """,
            source: "https://www.dell.com/en-us/shopping/monitor-features", sourceTitle: "Dell display technologies",
            subsection: "Panel types"),
        // Canonical reading entry oled: keep this ID stable for internal destinations while editing its
        // display content.
        GuideArticle(
            id: "oled", title: "OLED displays", category: "Peripherals and displays",
            icon: "book.closed", summary: "Per-pixel light, fast motion, and static-content tradeoffs.",
            body: """
                OLED pixels emit their own light. This enables deep blacks, per-pixel contrast, and fast pixel response without an LCD backlight. It can make dark scenes and motion look excellent, while not improving the PC’s rendered FPS.
                
                Long-lived static content can cause uneven wear or burn-in. Brightness can vary with screen content, and text clarity depends on subpixel layout and software rendering. Review the exact model’s warranty, care features, full-screen brightness, reflections, and behavior in your room.
                
                OLED is a broad family. QD-OLED, WOLED, and Tandem OLED describe different or overlapping aspects of how the panel produces light and color. None alone guarantees better text, accuracy, or long-term durability.
                """,
            source: "https://www.asus.com/blog/oled-monitor-buying-guide/", sourceTitle: "ASUS OLED buying guide",
            subsection: "Panel types"),
        // Canonical reading entry qd-oled: keep this ID stable for internal destinations while editing its
        // display content.
        GuideArticle(
            id: "qd-oled", title: "QD-OLED displays", category: "Peripherals and displays",
            icon: "book.closed", summary: "OLED emission with quantum-dot color conversion.",
            body: """
                QD-OLED uses OLED light emission with quantum dots to produce colors. It can offer strong color volume and very fast response, but performance depends on the exact panel generation and monitor.
                
                Check ambient-light black levels, reflections, text fringing, full-screen brightness, warranty coverage, and burn-in care. A colorful demonstration video is not a substitute for testing desktop text or your normal room lighting.
                
                QD-OLED is not Mini LED: Mini LED is an LCD backlight approach. Compare measured whole-monitor performance and input compatibility rather than choosing only by technology name.
                """,
            source: "https://www.asus.com/blog/oled-monitor-buying-guide/", sourceTitle: "ASUS OLED buying guide",
            subsection: "Panel types"),
        // Canonical reading entry mini-led: keep this ID stable for internal destinations while editing its
        // display content.
        GuideArticle(
            id: "mini-led", title: "Mini LED and local dimming", category: "Peripherals and displays",
            icon: "book.closed", summary: "A backlight technology, not a competing LCD panel type.",
            body: """
                Mini LED uses small LEDs in an LCD backlight, often divided into local dimming zones. The LCD panel can still be IPS, VA, or another type. This differs from OLED’s self-emissive pixels.
                
                More and better-controlled zones can improve HDR contrast, but bright objects may create blooming on a dark background. Zone count alone does not measure algorithm quality, response speed, or brightness accuracy.
                
                Mini LED can suit bright rooms and static desktop work. Check local dimming in SDR and HDR, input latency, subtitle blooming, color accuracy, and whether the behavior remains good at your chosen refresh rate.
                """,
            source: "https://www.asus.com/displays-desktops/monitors/proart/proart-display-pa27ucx/", sourceTitle: "ASUS Mini LED display example",
            subsection: "Panel types"),
        // Canonical reading entry tandem-oled: keep this ID stable for internal destinations while editing
        // its display content.
        GuideArticle(
            id: "tandem-oled", title: "Tandem OLED displays", category: "Peripherals and displays",
            icon: "book.closed", summary: "Stacked emissive layers; verify the actual monitor.",
            body: """
                Tandem OLED uses stacked light-emitting layers. The approach can improve brightness or efficiency for a given workload, but the result depends on the complete panel and product design. It is not a guarantee against burn-in.
                
                Do not treat Tandem OLED as one uniform panel or a synonym for QD-OLED. Products can use different color layouts and optical treatments. Check the exact generation, subpixel structure, text clarity, real full-screen brightness, reflections, and warranty terms.
                
                For gaming and creative work, compare measured motion, HDR, color accuracy, and ports. Multi-layer marketing alone does not establish lower latency, higher sustained brightness, or a specific lifespan.
                """,
            source: "https://press.asus.com/news/press-releases/rog-swift-oled-pg27ucwm-pg32ucwm/", sourceTitle: "ASUS Tandem RGB OLED announcement",
            subsection: "Panel types"),
        // Canonical reading entry balance: keep this ID stable for internal destinations while editing its
        // display content.
        GuideArticle(
            id: "balance", title: "Avoid bottlenecks by matching the workload", category: "PC building essentials",
            icon: "book.closed", summary: "There is no universal bottleneck percentage.",
            body: """
                A bottleneck is whatever limits the task right now. In a game it can change with the scene, resolution, graphics settings, and target frame rate. CPU, GPU, RAM, storage, cooling, or software can each be the limit. Every system has limits; the goal is sensible spending for your applications.
                
                Use measurements from the games and tasks you care about. CPU-limited high-refresh play may benefit from a stronger processor; high-resolution graphics work often benefits more from a GPU. Low total CPU use does not rule out one saturated thread. Generic bottleneck calculators cannot predict every workload.
                
                Budget for an appropriate monitor, power supply, storage capacity, and cooling. Fix insufficient RAM or overheating before assuming the most expensive part will solve the problem. Compare total platform upgrade cost and the actual time or experience you gain.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/what-is-bottlenecking-my-pc.html", sourceTitle: "Intel bottleneck guide",
            subsection: "Plan a balanced build"),
        // Canonical reading entry networking: keep this ID stable for internal destinations while editing
        // its display content.
        GuideArticle(
            id: "networking", title: "Wired or Wi-Fi?", category: "PC building essentials",
            icon: "book.closed", summary: "Use Ethernet when practical; choose Wi-Fi deliberately.",
            body: """
                We recommend wired Ethernet wherever practical for a stationary PC. A good cable and suitable network ports usually provide stable latency and avoid shared radio interference. The slowest link, router, switch, internet connection, or remote server can still limit performance.
                
                Wi-Fi is useful when running a cable is impractical or mobility matters. Check the PC adapter, router, antennas, frequency-band support, placement, walls, and local interference. Wi-Fi generation names alone do not guarantee speed or low latency. Connect the supplied antennas even if the adapter is built into the motherboard.
                
                Internet speed and local-network speed are different. Faster internet does not automatically improve game-server latency, and a faster local link helps large file transfers only when storage and the other device can keep up. Bluetooth connects many peripherals but is not a replacement for Ethernet.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/wired-vs-wifi-gaming.html", sourceTitle: "Intel Wi-Fi versus Ethernet",
            subsection: "Connectivity"),
        // Canonical reading entry assembly: keep this ID stable for internal destinations while editing its
        // display content.
        GuideArticle(
            id: "assembly", title: "Assembly and first-boot essentials", category: "PC building essentials",
            icon: "book.closed", summary: "Manuals, power, mounting, and a patient first boot.",
            body: """
                Read the motherboard and case manuals before assembly. Shut down, disconnect power, and use appropriate static precautions. Handle boards by their edges; never force keyed parts. Verify standoff positions, cooler protective-film removal, thermal paste, fan connections, and the CPU power cable.
                
                Connect the display to the GPU when using a dedicated graphics card. An integrated GPU only works if the CPU and motherboard support it. First boot can take longer during memory training; follow the board’s diagnostic guidance before repeatedly cutting power.
                
                Check detected CPU, RAM, storage, temperatures, and fan operation. Install supported drivers and operating-system updates, then test stability before optional tuning. Keep important data backed up. The app’s compatibility checks do not replace exact manuals or physical inspection.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Build and check"),
        // Canonical reading entry storage-guide: keep this ID stable for internal destinations while
        // editing its display content.
        GuideArticle(
            id: "storage-guide", title: "Storage: SSDs, NVMe, and backups", category: "Storage and power",
            icon: "book.closed", summary: "Faster access and enough space for real projects.",
            body: """
                An SSD can dramatically improve boot, load, and file-access times compared with a hard drive. Faster NVMe storage can help large transfers, project caches, and some asset-heavy workflows. It usually does not fix CPU- or GPU-limited FPS. Sustained speed can differ from short advertised bursts.
                
                M.2 describes a physical format, while NVMe describes a protocol typically using PCIe; some M.2 drives use SATA instead. Check slot protocol, length, lanes, heat-sink clearance, and shared-port restrictions in the motherboard manual.
                
                Capacity, endurance, warranty, and backups matter alongside speed. A drive-health report cannot guarantee future life. Keep independent backups of important files; RAID is not a backup.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Storage"),
        // Canonical reading entry power-guide: keep this ID stable for internal destinations while editing
        // its display content.
        GuideArticle(
            id: "power-guide", title: "Power supplies and safe connections", category: "Storage and power",
            icon: "book.closed", summary: "Capacity, quality, connectors, and platform needs.",
            body: """
                The PSU supplies power to the whole PC. Choose a reputable model with the exact connectors, sustained capacity, and transient-load support required by your CPU and GPU. Efficiency ratings describe conversion efficiency under defined conditions, not an overall quality or safety grade.
                
                A suitable power supply can prevent instability under load, but excess wattage alone does not increase performance. Check the case’s supported power-supply format and cable space. Follow component-maker guidance for adapters and separate cables.
                
                Never assume modular cables from two power supplies are interchangeable, even if the plugs fit. Never open a PSU: internal components can retain dangerous charge. An unknown used unit can be false economy; prioritize verifiable condition and suitable protection.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Power"),
        // Canonical reading entry cores: keep this ID stable for internal destinations while editing its
        // display content.
        GuideArticle(
            id: "cores", title: "CPU cores and threads", category: "PC terms",
            icon: "book.closed", summary: "A plain-language explanation and practical checks.",
            body: """
                A core executes instructions. A thread is a stream of work scheduled on a processor; some cores support multiple hardware threads. More threads do not mean the same number of full cores. Applications vary in how much work they can parallelize.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Definitions"),
        // Canonical reading entry clocks: keep this ID stable for internal destinations while editing its
        // display content.
        GuideArticle(
            id: "clocks", title: "Clock speed and boost", category: "PC terms",
            icon: "book.closed", summary: "A plain-language explanation and practical checks.",
            body: """
                Clock speed counts cycles per second. GHz means billions of cycles per second. Work per cycle differs across designs, so frequency alone cannot rank different processors. Boost depends on power, temperature, active cores, firmware, and workload.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Definitions"),
        // Canonical reading entry cache: keep this ID stable for internal destinations while editing its
        // display content.
        GuideArticle(
            id: "cache", title: "Processor cache", category: "PC terms",
            icon: "book.closed", summary: "A plain-language explanation and practical checks.",
            body: """
                Cache is fast memory near processor execution units. Keeping frequently used data nearby can reduce waiting. Extra cache can help some games substantially and do little for other tasks. Capacity alone does not establish performance or compatibility.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Definitions"),
        // Canonical reading entry architecture: keep this ID stable for internal destinations while editing
        // its display content.
        GuideArticle(
            id: "architecture", title: "Processor architecture", category: "PC terms",
            icon: "book.closed", summary: "A plain-language explanation and practical checks.",
            body: """
                Architecture describes how a processor is designed. IPC means instructions per cycle and varies by workload. Generation names, frequency, and core count do not capture all performance differences; use comparable real tests.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Definitions"),
        // Canonical reading entry socket: keep this ID stable for internal destinations while editing its
        // display content.
        GuideArticle(
            id: "socket", title: "CPU socket", category: "PC terms",
            icon: "book.closed", summary: "A plain-language explanation and practical checks.",
            body: """
                A socket is the motherboard’s physical and electrical processor connection. A matching socket is necessary for a socketed processor, but chipset support, BIOS support, power delivery, and the exact board revision must also match.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Definitions"),
        // Canonical reading entry chipset: keep this ID stable for internal destinations while editing its
        // display content.
        GuideArticle(
            id: "chipset", title: "Motherboard chipset", category: "PC terms",
            icon: "book.closed", summary: "A plain-language explanation and practical checks.",
            body: """
                The chipset supplies and coordinates platform connections. Its name helps identify capabilities, but the exact motherboard design determines available ports and lane sharing. Consult the support list and manual for compatibility.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Definitions"),
        // Canonical reading entry bios: keep this ID stable for internal destinations while editing its
        // display content.
        GuideArticle(
            id: "bios", title: "BIOS and UEFI firmware", category: "PC terms",
            icon: "book.closed", summary: "A plain-language explanation and practical checks.",
            body: """
                Motherboard firmware initializes hardware before the operating system loads. UEFI is the modern firmware interface, often still called BIOS. A CPU may require a minimum firmware version. Follow the exact board maker’s update and recovery procedure.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Definitions"),
        // Canonical reading entry form-factor: keep this ID stable for internal destinations while editing
        // its display content.
        GuideArticle(
            id: "form-factor", title: "Form factor", category: "PC terms",
            icon: "book.closed", summary: "A plain-language explanation and practical checks.",
            body: """
                Form factor describes physical dimensions and mounting conventions. Match the motherboard, case, power supply, and cooler as a complete system. E-ATX widths vary. A shared marketing label does not replace actual measurements.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Definitions"),
        // Canonical reading entry ddr: keep this ID stable for internal destinations while editing its
        // display content.
        GuideArticle(
            id: "ddr", title: "DDR memory generations", category: "PC terms",
            icon: "book.closed", summary: "A plain-language explanation and practical checks.",
            body: """
                DDR labels generations of system memory. Generations differ electrically and physically; DDR4 and DDR5 cannot be swapped in the same slot. DIMM and SO-DIMM describe different module formats. Follow the exact CPU and motherboard memory requirements.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Definitions"),
        // Canonical reading entry memory-speed: keep this ID stable for internal destinations while editing
        // its display content.
        GuideArticle(
            id: "memory-speed", title: "Memory speed and latency", category: "PC terms",
            icon: "book.closed", summary: "A plain-language explanation and practical checks.",
            body: """
                MT/s counts transfers per second. Latency describes how long an access takes; timing cycles must be considered with the transfer rate. Channels describe parallel memory connections to the CPU. More bandwidth can help some tasks, but capacity and stability come first.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Definitions"),
        // Canonical reading entry memory-profiles: keep this ID stable for internal destinations while
        // editing its display content.
        GuideArticle(
            id: "memory-profiles", title: "XMP, EXPO, and the QVL", category: "PC terms",
            icon: "book.closed", summary: "A plain-language explanation and practical checks.",
            body: """
                XMP and EXPO store optional memory settings that may be overclocking. A QVL is a vendor’s tested-parts list, not a guarantee for every combination. Verify exact kits, slot population, CPU, and BIOS support, and test stability.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Definitions"),
        // Canonical reading entry vram: keep this ID stable for internal destinations while editing its
        // display content.
        GuideArticle(
            id: "vram", title: "VRAM: graphics memory", category: "PC terms",
            icon: "book.closed", summary: "A plain-language explanation and practical checks.",
            body: """
                VRAM stores textures, frame buffers, scenes, and supported compute data for the GPU. Insufficient capacity can cause stutter or prevent a workload from running. More capacity alone does not indicate faster rendering.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Definitions"),
        // Canonical reading entry pcie: keep this ID stable for internal destinations while editing its
        // display content.
        GuideArticle(
            id: "pcie", title: "PCIe lanes and generations", category: "PC terms",
            icon: "book.closed", summary: "A plain-language explanation and practical checks.",
            body: """
                PCIe is an expansion connection used by graphics cards, storage, and other devices. Generations and lane counts affect bandwidth. Slots can be physically large but electrically narrower, and devices may share resources. Check the motherboard’s lane map.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Definitions"),
        // Canonical reading entry fps: keep this ID stable for internal destinations while editing its
        // display content.
        GuideArticle(
            id: "fps", title: "FPS, frame times, and 1% lows", category: "PC terms",
            icon: "book.closed", summary: "A plain-language explanation and practical checks.",
            body: """
                FPS counts completed frames per second. Frame time measures the interval between frames and helps expose stutter. A 1% low summarizes a slow portion of a run using the publisher’s method; it is not the absolute minimum. Compare matching test conditions.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Definitions"),
        // Canonical reading entry resolution: keep this ID stable for internal destinations while editing
        // its display content.
        GuideArticle(
            id: "resolution", title: "Resolution and refresh rate", category: "PC terms",
            icon: "book.closed", summary: "A plain-language explanation and practical checks.",
            body: """
                Resolution counts image pixels. Refresh rate, in Hz, is how often a display updates. Higher resolution usually adds graphics work; higher refresh can improve motion if frame delivery keeps up. Ports, cables, and the display must support the desired mode.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Definitions"),
        // Canonical reading entry ray-tracing: keep this ID stable for internal destinations while editing
        // its display content.
        GuideArticle(
            id: "ray-tracing", title: "Ray tracing", category: "PC terms",
            icon: "book.closed", summary: "A plain-language explanation and practical checks.",
            body: """
                Ray tracing models paths of light for supported visual effects. It can increase rendering work substantially. Compare the same game, effect settings, and resolution; a raster score alone does not predict ray-tracing performance.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Definitions"),
        // Canonical reading entry upscaling: keep this ID stable for internal destinations while editing
        // its display content.
        GuideArticle(
            id: "upscaling", title: "Upscaling", category: "PC terms",
            icon: "book.closed", summary: "A plain-language explanation and practical checks.",
            body: """
                Upscaling reconstructs an output image from a lower internal resolution. DLSS, FSR, and XeSS are technology families with version- and game-specific support. Compare image quality and latency as well as frame rate. Upscaled results are not native-resolution results.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Definitions"),
        // Canonical reading entry frame-generation: keep this ID stable for internal destinations while
        // editing its display content.
        GuideArticle(
            id: "frame-generation", title: "Frame generation", category: "PC terms",
            icon: "book.closed", summary: "A plain-language explanation and practical checks.",
            body: """
                Frame generation synthesizes additional displayed frames. It can improve perceived motion but does not update game simulation or input at the displayed rate. Hardware and game support vary. Inspect latency, artifacts, and the underlying rendered frame rate.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Definitions"),
        // Canonical reading entry bottleneck: keep this ID stable for internal destinations while editing
        // its display content.
        GuideArticle(
            id: "bottleneck", title: "Bottlenecks", category: "PC terms",
            icon: "book.closed", summary: "A plain-language explanation and practical checks.",
            body: """
                A bottleneck is the resource limiting a particular task at a particular moment. It can change with settings, scenes, and applications. There is no universal bottleneck percentage for a pair of components. Measure the task you want to improve.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Definitions"),
        // Canonical reading entry thermals: keep this ID stable for internal destinations while editing its
        // display content.
        GuideArticle(
            id: "thermals", title: "Thermal throttling and airflow", category: "PC terms",
            icon: "book.closed", summary: "A plain-language explanation and practical checks.",
            body: """
                Components reduce operating speed when thermal or power limits require it. Adequate coolers and case airflow can preserve sustained performance. Follow mounting and clearance requirements; excess cooling does not automatically make a stable system faster.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Definitions"),
        // Canonical reading entry psu: keep this ID stable for internal destinations while editing its
        // display content.
        GuideArticle(
            id: "psu", title: "PSU: power supply", category: "PC terms",
            icon: "book.closed", summary: "A plain-language explanation and practical checks.",
            body: """
                A power supply converts wall power for PC components. Capacity, connector support, protection, and quality matter. Never mix modular cables without verified compatibility and never open the unit. More rated wattage alone does not increase performance.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Definitions"),
        // Canonical reading entry tdp: keep this ID stable for internal destinations while editing its
        // display content.
        GuideArticle(
            id: "tdp", title: "TDP and power limits", category: "PC terms",
            icon: "book.closed", summary: "A plain-language explanation and practical checks.",
            body: """
                TDP is a vendor-defined thermal design specification, not a universal maximum electrical draw. Sustained and turbo limits differ by model, system, and firmware. Compare measured power under the same workload and use the maker’s system requirements.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Definitions"),
        // Canonical reading entry ssd: keep this ID stable for internal destinations while editing its
        // display content.
        GuideArticle(
            id: "ssd", title: "SSDs and hard drives", category: "PC terms",
            icon: "book.closed", summary: "A plain-language explanation and practical checks.",
            body: """
                Storage retains files when power is off. SSDs generally access data faster than mechanical hard drives. Capacity, sustained performance, endurance, and backups all matter. Faster storage mainly improves waiting on data rather than all compute or graphics work.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Definitions"),
        // Canonical reading entry nvme: keep this ID stable for internal destinations while editing its
        // display content.
        GuideArticle(
            id: "nvme", title: "NVMe, SATA, and M.2", category: "PC terms",
            icon: "book.closed", summary: "A plain-language explanation and practical checks.",
            body: """
                M.2 describes a connector and module format. NVMe is a storage protocol typically over PCIe; SATA is a different interface. Not every M.2 slot accepts every M.2 drive. Check protocol, physical length, and lane-sharing rules.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Definitions"),
        // Canonical reading entry ethernet: keep this ID stable for internal destinations while editing its
        // display content.
        GuideArticle(
            id: "ethernet", title: "Ethernet: wired networking", category: "PC terms",
            icon: "book.closed", summary: "A plain-language explanation and practical checks.",
            body: """
                Ethernet connects devices by cable to a local network. It is a strong choice for stable stationary-PC connections. The slowest network port, cable, switch, router, server, or storage device can limit results; a cable does not guarantee low internet latency.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Definitions"),
        // Canonical reading entry wifi: keep this ID stable for internal destinations while editing its
        // display content.
        GuideArticle(
            id: "wifi", title: "Wi-Fi and Bluetooth", category: "PC terms",
            icon: "book.closed", summary: "A plain-language explanation and practical checks.",
            body: """
                Wi-Fi connects to a local network over radio. Placement, antennas, interference, router and adapter capability affect results. Bluetooth connects many nearby peripherals and is a separate technology. Wired Ethernet is usually preferable when practical for a stationary PC.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Definitions"),
        // Canonical reading entry usb: keep this ID stable for internal destinations while editing its
        // display content.
        GuideArticle(
            id: "usb", title: "USB and USB-C", category: "PC terms",
            icon: "book.closed", summary: "A plain-language explanation and practical checks.",
            body: """
                USB connects peripherals and can carry power. USB-C specifies a connector shape, not a guaranteed data rate, charging wattage, or display output. Check the capabilities of the computer port, cable, dock, and device together.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Definitions"),
        // Canonical reading entry display-ports: keep this ID stable for internal destinations while
        // editing its display content.
        GuideArticle(
            id: "display-ports", title: "DisplayPort and HDMI", category: "PC terms",
            icon: "book.closed", summary: "A plain-language explanation and practical checks.",
            body: """
                DisplayPort and HDMI carry display signals. The complete source-port, cable, and monitor combination determines available resolution, refresh rate, and features. A connector fitting physically does not establish support for every advertised mode.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Definitions"),
        // Canonical reading entry hdr: keep this ID stable for internal destinations while editing its
        // display content.
        GuideArticle(
            id: "hdr", title: "HDR, SDR, and local dimming", category: "PC terms",
            icon: "book.closed", summary: "A plain-language explanation and practical checks.",
            body: """
                HDR supports a wider luminance range than SDR when the source, software, and display support it. LCD local dimming adjusts backlight zones; light around small bright objects is called blooming. A logo or peak-brightness claim alone cannot establish display quality.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Definitions"),
        // Canonical reading entry adaptive-sync: keep this ID stable for internal destinations while
        // editing its display content.
        GuideArticle(
            id: "adaptive-sync", title: "Adaptive sync and display response", category: "PC terms",
            icon: "book.closed", summary: "A plain-language explanation and practical checks.",
            body: """
                Adaptive sync matches display updates to variable frame delivery within a supported range. Response time describes pixel transitions; input latency describes delay before input becomes visible. Excess overdrive can cause overshoot. Strobing can improve motion clarity with brightness or flicker tradeoffs.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Definitions"),
        // Canonical reading entry burn-in: keep this ID stable for internal destinations while editing its
        // display content.
        GuideArticle(
            id: "burn-in", title: "OLED burn-in and text clarity", category: "PC terms",
            icon: "book.closed", summary: "A plain-language explanation and practical checks.",
            body: """
                Burn-in is persistent uneven wear of emissive pixels. Subpixel arrangements affect how text edges render and can create visible color fringing. Care features and warranties vary; check the exact display and your mix of static and moving content.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Definitions"),
        // Canonical reading entry lcd: keep this ID stable for internal destinations while editing its
        // display content.
        GuideArticle(
            id: "lcd", title: "LCD and display backlights", category: "PC terms",
            icon: "book.closed", summary: "A plain-language explanation and practical checks.",
            body: """
                An LCD modulates a separate light source. IPS, VA, and TN are LCD panel technologies; Mini LED describes a backlight option. OLED emits light at the pixels instead. Compare the complete display, not a single technology name.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Definitions"),
        // Canonical reading entry benchmark: keep this ID stable for internal destinations while editing
        // its display content.
        GuideArticle(
            id: "benchmark", title: "Benchmarks and relative indices", category: "PC terms",
            icon: "book.closed", summary: "A plain-language explanation and practical checks.",
            body: """
                A benchmark measures a defined workload under specified conditions. A relative index rescales results to a reference. Interpolation estimates between known points; it is not a new test. Scores from different suites or workloads cannot be compared just because both use 100 as a reference.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Definitions"),
        // Canonical reading entry compute: keep this ID stable for internal destinations while editing its
        // display content.
        GuideArticle(
            id: "compute", title: "Raw compute and applications", category: "PC terms",
            icon: "book.closed", summary: "A plain-language explanation and practical checks.",
            body: """
                Compute performance depends on the application, algorithm, precision, software backend, memory, and degree of parallel work. CPU single-thread and multi-thread studies answer different questions. GPU rendering and video encoders are separate capabilities; no one raw-compute score predicts every application.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Definitions"),
        // Canonical reading entry drivers: keep this ID stable for internal destinations while editing its
        // display content.
        GuideArticle(
            id: "drivers", title: "Drivers and operating-system support", category: "PC terms",
            icon: "book.closed", summary: "A plain-language explanation and practical checks.",
            body: """
                Drivers let the operating system and applications use hardware. Supported versions, APIs, security updates, and application backends matter, especially with older parts. A device fitting electrically does not guarantee supported modern software.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Definitions"),
        // Canonical reading entry backup: keep this ID stable for internal destinations while editing its
        // display content.
        GuideArticle(
            id: "backup", title: "Backups and storage health", category: "PC terms",
            icon: "book.closed", summary: "A plain-language explanation and practical checks.",
            body: """
                A backup is an independent recoverable copy of important data. RAID can improve availability or performance but is not a substitute for backup. A passing health check or short test cannot guarantee a device will never fail.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Definitions"),
        // Canonical reading entry static: keep this ID stable for internal destinations while editing its
        // display content.
        GuideArticle(
            id: "static", title: "Static precautions and safe assembly", category: "PC terms",
            icon: "book.closed", summary: "A plain-language explanation and practical checks.",
            body: """
                Disconnect power before changing components and follow the manuals for electrostatic precautions, mounting standoffs, and thermal paste. Memory training can make first boot slower. Do not force connectors or interrupt firmware updates without following recovery instructions.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Definitions"),
        // Canonical reading entry market-value: keep this ID stable for internal destinations while editing
        // its display content.
        GuideArticle(
            id: "market-value", title: "Market value and comparable sales", category: "PC terms",
            icon: "book.closed", summary: "A plain-language explanation and practical checks.",
            body: """
                Market value is a range supported by recent comparable transactions, not one optimistic asking price. Match model, condition, location, shipping, and included accessories. The median is the middle sale; the average can be distorted by outliers or mismatched listings.
                """,
            source: "https://www.intel.com/content/www/us/en/gaming/resources/how-to-build-a-gaming-pc.html", sourceTitle: "Building guide",
            subsection: "Definitions"),
        // Canonical reading entry sqlite: keep this ID stable for internal destinations while editing its
        // display content.
        GuideArticle(
            id: "sqlite", title: "SQLite and offline snapshots", category: "PC terms",
            icon: "book.closed", summary: "How a bundled hardware catalog works.",
            body: """
                SQLite is an embedded database stored in a file. This app reads its bundled hardware snapshots offline. The database format does not guarantee source accuracy or live freshness. Each import needs source attribution, validation, and an explicit update date.
                """,
            source: "https://www.sqlite.org/about.html", sourceTitle: "About SQLite",
            subsection: "Definitions"),
    ]
}

enum GuideTerms {
    // Keys must name actual article IDs. Each literal alias points to one canonical
    // page; longest-first matching in GuideGlossary handles phrases containing shorter aliases.
    static let aliases: [String: [String]] = [
        "cpu-basics": ["CPU", "CPUs", "processor", "processors"],
        "gpu-basics": ["GPU", "GPUs", "graphics card", "graphics cards"],
        "ram-basics": ["RAM", "memory kit", "RAM kit"],
        "case-basics": ["case", "cases"],
        "motherboard-basics": ["motherboard", "motherboards", "mobo"],
        "peripherals": ["peripherals", "peripheral"],
        "ips": ["IPS"],
        "va": ["VA"],
        "tn": ["TN"],
        "oled": ["OLED", "WOLED"],
        "qd-oled": ["QD OLED", "QD-OLED"],
        "mini-led": ["Mini LED", "Mini-LED"],
        "tandem-oled": ["Tandem OLED", "Tandem RGB OLED"],
        "raster": ["rasterization", "raster", "native rendering"],
        "cores": ["cores", "core count", "threads", "single-thread", "multi-thread"],
        "clocks": ["clock speed", "clock rate", "clocks", "boost", "GHz"],
        "cache": ["cache", "3D V-Cache", "X3D"],
        "architecture": ["architecture", "architectures", "IPC"],
        "socket": ["socket", "sockets"],
        "chipset": ["chipset", "chipsets"],
        "bios": ["BIOS", "UEFI", "firmware"],
        "form-factor": ["form factor", "form factors", "ATX", "microATX", "Mini-ITX", "E-ATX"],
        "ddr": ["DDR4", "DDR5", "DDR", "DIMM", "SO-DIMM"],
        "memory-speed": ["MT/s", "CAS latency", "memory latency", "memory bandwidth", "dual-channel", "channels"],
        "memory-profiles": ["XMP", "EXPO", "QVL"],
        "vram": ["VRAM"],
        "pcie": ["PCIe", "lanes", "lane sharing"],
        "fps": ["FPS", "frame rate", "frame rates", "frame time", "frame times", "1% lows"],
        "resolution": ["resolution", "refresh rate", "1080p", "1440p", "4K", "Hz"],
        "ray-tracing": ["ray tracing", "ray-traced"],
        "upscaling": ["upscaling", "DLSS", "FSR", "XeSS"],
        "frame-generation": ["frame generation", "generated frames", "generated-frame"],
        "bottleneck": ["bottleneck", "bottlenecks", "CPU-limited", "GPU-limited"],
        "thermals": ["thermal throttling", "airflow", "temperatures", "cooler", "cooling", "radiator"],
        "psu": ["PSU", "power supply", "power supplies", "power-supply"],
        "tdp": ["TDP", "power limits", "power limit", "W"],
        "ssd": ["SSD", "SSDs", "hard drive", "hard drives", "storage"],
        "nvme": ["NVMe", "SATA", "M.2"],
        "ethernet": ["Ethernet", "wired networking", "wired connectivity"],
        "wifi": ["Wi-Fi", "wifi", "Bluetooth", "wireless"],
        "usb": ["USB-C", "USB", "docks"],
        "display-ports": ["DisplayPort", "HDMI", "display outputs"],
        "hdr": ["HDR", "SDR", "local dimming", "blooming"],
        "adaptive-sync": ["adaptive sync", "response times", "response time", "input latency", "overshoot", "strobing"],
        "burn-in": ["burn-in", "subpixel", "subpixels", "text fringing", "color fringing"],
        "lcd": ["LCD", "backlight", "backlights"],
        "benchmark": ["benchmark", "benchmarks", "relative index", "index", "normalized", "interpolation"],
        "compute": ["raw compute", "compute", "rendering", "compilation", "encoding", "hardware encoder", "parallel"],
        "drivers": ["drivers", "driver", "operating system", "operating-system"],
        "backup": ["backups", "backup", "RAID", "storage health"],
        "static": ["static precautions", "standoffs", "thermal paste", "memory training"],
        "market-value": ["market value", "median", "sold listings", "Sold Items"],
        "sqlite": ["SQLite"],
    ]
}
