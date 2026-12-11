CPU snapshot maintenance

The app reads Models/CPUData.sqlite through the typed read-only loader. Wikipedia supplies specifications, NOT gaming or compute benchmarks. The selectable build-parts catalog is separate. Do not automatically add these reference records to saved builds or change compatibility rules.

build_cpu_data.py requires Python3 and beautifulsoup4 (maintenance only; this is not an app dependency). The initial research used BeautifulSoup4 4.15.0 in a temporary tools directory. Download the eight WIKI_PAGES constants from https://en.wikipedia.org/wiki/<name> into a source directory, preserving basename plus .html. Also download:
https://www.tomshardware.com/reviews/cpu-hierarchy,4312.html -> cpu-hierarchy,4312.html.html
https://www.tomshardware.com/reviews/cpu-hierarchy,4312-2.html -> cpu-hierarchy,4312-2.html.html

Run from project root:
python3 Tools/CPUData/build_cpu_data.py --sources /path/to/html --output 'Red Computing/Models/CPUData.sqlite' --report Documentation/LearnCPU2026-12-10/CPUImportReport.json

For the recorded snapshot, CPUImportReport.json stores the SHA256 of every downloaded HTML input and Wikipedia revision IDs. Wikipedia permanent revisions can be retrieved through https://en.wikipedia.org/w/index.php?oldid=<id>. The two publisher pages are mutable. Refetching today may not reproduce old bytes. Original HTML is a temporary research input and is not bundled into the app/repository. Do not claim a deterministic historical rebuild from changed sources. DATE in the script records this snapshot; update it deliberately for a new reviewed import. The app's requested release range remains2008–2026 unless changed by the owner.

The importer expands row/column spans, records only recognized names with supported release dates, preserves unknown fields as NULL, retains the earliest row among same marketed/family/category revisions and prefers richer overlapping family-table records. A category's parent headings identify desktop/laptop/workstation. This is a curated import, not exhaustive product coverage or independent verification of every table cell. Review the counts/by-year/by-vendor/category, unmatched benchmark names, sampled specs, and source links whenever refreshing. Never silently invent an alias to fix a source typo. Current source row 'Ryzen7 7900X3D' is unmatched rather than rewritten as Ryzen9.

Benchmark import uses the1080p column for gaming and the identified application-score column for compute. Other resolutions are not substitutes. Multi-configuration slash scores are omitted; original source-row labels preserve memory/other conditions. Current and historical studies stay separate. Stock input percentages are not FPS and do not share a universal reference. Matching Threadripper workstation rows uses the same exact product identity with the optional Ryzen branding normalized.

Interpolation: linear between uniquely bounding measured peers in the same study/vendor/family/category with identical core/thread counts, normalized cache specifications and X3D class. Gaming/single-thread coordinate is boostGHz; multi-thread coordinate is baseGHz. Refuse exact-coordinate ties, duplicate bounding coordinates, missing specs, extrapolation, inverted score trends and recursive estimates. These are explicitly rough heuristic estimates, not calibrated predictors or confidence intervals. Preserve anchorIDs, formula/coordinates and scores. Source/index coverage limitations are part of the UI and CPUDataNotice.txt; do not hide them to fill the chart.

Run CPUComparisonTests and LearningLibraryTests plus affected search/filter/navigation tests, build the actual app and exercise CPU/learning UI on phone/tablet after imports. The independent data-check record recomputes every estimate and verifies SQLite integrity/foreign keys. Distribution/content-rights review remains an owner release task; attribution alone does not prove all uses are permitted. No benchmark article prose/images are bundled.
