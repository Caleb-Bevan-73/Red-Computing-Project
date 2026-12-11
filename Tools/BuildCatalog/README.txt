RED COMPUTING — BUILD CATALOG MAINTENANCE

Purpose
Keep My Builds aligned with installable desktop/workstation hardware in the bundled
CPU/GPU comparison snapshots, without changing comparison scores or existing saves.
The generator is maintenance-only Python 3 using the standard library. The app has
no Python, download, retailer, pricing or new network dependency.

Regenerate
1. Obtain the exact GPU catalog already referenced by Models/GPUDataNotice.txt:
   https://huggingface.co/datasets/Jr23xd23/gpu-database/resolve/8c6d6d459f7a32ccea0f00eba926e6902f017672/data/all-gpus.json
   SHA256: be4f2313caac53404c2f13648e75bddc9e07a062eb2f462554ccd97922f7d4ba
   The reviewed copy for this task is Documentation/BuildContinuity2026-12-11/Research/GPUOriginalCatalog.json.
2. From the repository root:
   python3 Tools/BuildCatalog/build_catalog.py --gpu-source Documentation/BuildContinuity2026-12-11/Research/GPUOriginalCatalog.json
3. Review Models/BuildCatalogSupplement.json, run the model suite and affected UI
   checks, update the evidence/index/history and capture relevant native changes.
   Changing the pinned GPU source requires reviewing new bus/slot classifications,
   updating its hash deliberately, and preserving the original comparison variants.

To verify reproducibility without rewriting the bundled resource, run the same
command with --check. It fails if the reviewed inputs would produce different bytes.

Identity
- Preserve ComponentCatalog.legacyParts IDs, especially 7600/14600k/7800xt/4070s.
- Explicit legacyLinks associate those IDs with comparison IDs; they are not renamed.
- New CPU/GPU IDs use cpu-/gpu- prefixes plus their exact comparison ID.
- Manufacturer SKUs remain in visible details. Build IDs obey the existing portable
  identifier contract (ASCII, <=128 UTF8 bytes, no slash); the two DDR4 kit IDs use
  '-' where their printed manufacturer SKU has '/'. No namespace/schema bump.
- comparisonID links notes to the highlighted Compare record without selecting a
  build part implicitly. Build and comparison selections remain independent.

Eligibility
- CPU: desktop/workstation records, excluding explicit BGA packages and reviewed
  soldered R/Tiger Lake-B variants. Laptop processors remain in Compare.
- GPU: individual nonmobile records, using the original source's installation bus
  and slot metadata. Integrated/soldered system graphics, grouped test families and
  MXM mobile modules remain comparison-only. Do not infer eligibility from a score.
- Historical PCI/AGP and desktop Apple MPX modules retain their actual interface;
  they need matching hardware, firmware, drivers and chassis. They are not PCIe
  equivalents. No claim that every record is currently sold or independently tested.
- Three existing explicit VRAM variants have documented family-bus aliases only.
  Their names, memory facts, IDs and scores are not merged with the source variant.
- Every comparison ID must be included or have an explicit exclusion reason.
  A new/unreviewed GPU interface/identity makes generation fail for manual review.

Adding other products in the six existing categories
Edit curated_products() with exact model/SKU, manufacturer specification/support
URL, useful distinguishing facts and typed specifications. Current additions cover
AM4/AM5/LGA1700/LGA1851 boards, DDR4/DDR5 kits, several NVMe capacities and
650/750/850/1000 W PSUs. These are representative mainstream product families,
not a claimed measured sales/popularity ranking. Cases/coolers/fans are out of scope.

Evidence policy
- Missing CPU/socket/memory limits, GPU PSU/cable guidance and CPU-dependent board
  wiring stay nil/unknown, not zero or an invented supported combination.
- Modern-platform socket/memory supplements are explicit and documented; older
  missing socket data is not guessed. CPU TDP is not a maximum planning allowance.
- CPU memory rates are keyed by generation: e.g. 14600K DDR4=3200, DDR5=5600.
  Filter membership includes each supported generation, so that CPU appears in
  both DDR4 and DDR5 results. Combined descriptions use a canonical display order.
- Motherboard supportedCPUs keys are BUILD IDs, with exact manufacturer BIOS
  evidence. Matching sockets alone never grant verified CPU support.
- PSU EPS connector count and independent cable count differ. RM650e (2025) has
  two ends on one pigtail cable: connector fit does not prove an independent route.
  That route remains conditional/manual-check instead of being wrongly rejected.
- Known conflicts still reject selection when other fields are unknown. Unknown
  compatibility stays selectable with warnings and can never become a full-PC pass.

Presentation and scale
Quick menus contain bounded suggested choices plus the selected part. Search
matches the complete category; the browser presents 30 results at a time. Typing
or changing filters resets the page, while selection/configuration refresh retains
the current page and the authoritative build. Query/filter counts cover all results.
Compatibility uses a prepared lookup. Direct selection validates one candidate;
it does not enumerate/evaluate every CPU or GPU. Complete option lists are cached
against the real configuration and invalidated after edits/open/recovery changes.

Validation
BuildCatalogTests verifies the comparison partition, portable roundtrip of EVERY
part ID, original identities, complete expanded save/search/share/reopen behavior,
known conflicts with partial evidence, pagination/hidden selections, generation-
specific memory rates, pigtail connector semantics and measured typing workload.
SearchTests/FilterTests deliberately retain the original 12-product fixture for
their existing deterministic matcher/cache cases; full-catalog integration is
covered separately. Do not remove assertions or audit findings to fit new data.

Runtime integrity
BuildCatalogSupplement loads and validates one bundled resource. Failure keeps the
original options, displays a catalog notice in the real app, and preserves unknown
saved IDs until the user explicitly changes them. Workspace and .redbuild formats
remain independent; they store IDs/retained information, not this internal JSON.

References and exact results
Documentation/BuildContinuity2026-12-11/Implementation.txt and its evidence files.
