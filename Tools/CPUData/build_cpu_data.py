#!/usr/bin/env python3
# Maintenance tooling only: the Swift app consumes its prepared resources and does not execute this module.
# Maintenance inputs and outputs are separate from the app’s offline resource-reading path.
"""Build the bundled relational CPU snapshot from cached public HTML (no app networking).
Requires beautifulsoup4 for this maintenance script only. Usage:
  python3 build_cpu_data.py --sources /path/to/cached/html --output 'Red Computing/Models/CPUData.sqlite'
Download the Wikipedia pages in WIKI_PAGES and Tom's Hardware hierarchy pages first.
No HTML/prose is copied into the app. See CPUDataNotice.txt for attribution and limitations.
"""

import argparse, hashlib, json, re, sqlite3
from collections import Counter
from pathlib import Path
from bs4 import BeautifulSoup

WIKI_PAGES = [
    "List_of_AMD_Ryzen_processors",
    "List_of_AMD_Phenom_processors",
    "List_of_AMD_FX_processors",
    "List_of_AMD_Athlon_II_processors",
    "List_of_AMD_accelerated_processing_units",
    "List_of_Intel_Core_processors",
    "List_of_Intel_Core_2_processors",
    "List_of_Intel_Core_mobile_processors",
]
DATE = "2026-12-10"


# Normalize extracted page text before interpreting a table field; the HTML itself is not bundled as article
# prose.
def clean(text):
    return re.sub(r"\s+", " ", text).strip()


# Expand row and column spans so every logical cell can be resolved without treating a missing cell as
# numeric zero.
def table_grid(table):
    """Expand row/column spans without interpreting missing values as zeros."""
    rows = []
    spans = {}
    for tr in table.find_all("tr"):
        if tr.find_parent("table") != table:
            continue
        # Seed columns occupied by rowspans from earlier rows. Decrement their
        # remaining lifetime separately from spans introduced by the current row.
        row = {k: v for k, (v, n) in spans.items()}
        nxt = {k: (v, n - 1) for k, (v, n) in spans.items() if n > 1}
        col = 0
        cells = tr.find_all(["td", "th"], recursive=False)
        for cell in cells:
            while col in row:
                col += 1
            # Remove citation superscripts from a clone so reference numbers do
            # not merge into a specification, while the source tree stays intact.
            copy = BeautifulSoup(str(cell), "html.parser")
            for sup in copy.select("sup"):
                sup.decompose()
            value = clean(copy.get_text(" ", strip=True))
            cs = int(re.sub(r"\D", "", str(cell.get("colspan", 1))) or 1)
            rs = int(re.sub(r"\D", "", str(cell.get("rowspan", 1))) or 1)
            for x in range(col, col + cs):
                row[x] = value
                if rs > 1:
                    nxt[x] = (value, rs - 1)
            col += cs
        if row:
            rows.append(
                (
                    [row.get(k, "") for k in range(max(row) + 1)],
                    all(c.name == "th" for c in cells),
                )
            )
        spans = nxt
    return rows


# Extract a supported numeric value from source text while keeping unavailable information distinct from
# zero.
def number(text):
    # A range is not an exact specification; preserve it as text elsewhere.
    text = text.strip()
    if re.search(r"\d\s*[–−—-]\s*\d", text):
        return None
    m = re.match(r"^(\d+(?:\.\d+)?)\s*(?:GHz)?$", text)
    return float(m[1]) if m else None


# Interpret the source core/thread-count representation through the importer’s explicit parsing rules.
def counts(text):
    m = re.fullmatch(r"(\d+)(?:\s*\((\d+)\))?", text.strip())
    return (int(m[1]), int(m[2]) if m[2] else None) if m else (None, None)


# Build a deterministic identifier component from normalized source text.
def slug(text):
    return re.sub("[^a-z0-9]+", "-", text.lower()).strip("-")


# Normalize a matching key without replacing the original readable catalog name.
def norm(text):
    text = (
        re.sub(r"\s*\(\$.*", "", text)
        .replace("Dual Edition", "")
        .replace("Intel ", "")
        .replace("AMD ", "")
    )
    if "Threadripper" in text:
        text = text.replace("Ryzen ", "")
    return re.sub(r"[^a-z0-9]", "", text.lower())


# Read cached catalog tables into typed record dictionaries, retaining source revision and identity
# information.
def read_catalog(folder):
    # Prepare an ID lookup once before processing individual products, keeping identity separate from list
    # position.
    records = {}
    sources = []
    skipped = Counter()
    for page in WIKI_PAGES:
        p = folder / (page + ".html")
        raw = p.read_bytes()
        soup = BeautifulSoup(raw, "html.parser")
        revision = re.search(r'"wgRevisionId"\s*:\s*(\d+)', raw.decode())
        if not revision:
            revision = re.search(r"oldid=(\d+)", raw.decode())
        sources.append(
            dict(
                url="https://en.wikipedia.org/wiki/" + page,
                sha256=hashlib.sha256(raw).hexdigest(),
                revision=revision[1] if revision else None,
            )
        )
        for ti, table in enumerate(soup.select("table.wikitable")):
            grid = table_grid(table)
            headers = []
            for values, is_header in grid:
                if is_header:
                    headers.append(values)
                else:
                    break
            if not headers:
                continue
            width = max(map(len, headers))
            # Collapse stacked headers into one description per physical column.
            # Preserve first occurrence so repeated spanning labels appear only once.
            hs = [
                " / ".join(dict.fromkeys(h[i] for h in headers if i < len(h) and h[i]))
                for i in range(width)
            ]

            # Resolve a supported column label within the table currently being interpreted.
            def column(regex):
                return next(
                    (i for i, h in enumerate(hs) if re.search(regex, h, re.I)), None
                )

            datecol = column(r"release|released|launch")
            # MSRP/release price is not a date.
            datecols = [
                i
                for i, h in enumerate(hs)
                if re.search(r"release|released|launch", h, re.I)
                and not re.search(r"price|MSRP", h, re.I)
            ]
            if not datecols:
                continue
            datecol = datecols[0]
            heading = table.find_previous(["h2", "h3", "h4", "h5"])
            heading = heading.get_text(" ", strip=True) if heading else ""
            caption = table.find("caption")
            caption = clean(caption.get_text(" ", strip=True)) if caption else ""
            # Walk outward through heading levels, ignoring previous sibling
            # sections. A repeated heading such as Value needs its enclosing family.
            parents = []
            for h in table.find_all_previous(["h2", "h3", "h4", "h5"]):
                level = int(h.name[1])
                if not parents or level < parents[-1][0]:
                    parents.append((level, clean(h.get_text(" ", strip=True))))
                if level == 2:
                    break
            context = " / ".join(x[1] for x in reversed(parents))
            family = heading
            if "Intel_Core_processors" in page:
                # Modern lists use repeated Premium/Value headings; the caption carries codename.
                family = caption or context
            family = re.sub(r"\[.*?\]", "", family).strip()
            category = (
                "laptop"
                if (
                    "mobile" in context.lower()
                    or "mobile_processors" in page
                    or any(
                        x in context.lower()
                        for x in ["high power", "low power", "handheld"]
                    )
                )
                else "desktop"
            )
            if any(
                x in (heading + " " + caption).lower()
                for x in ["threadripper", "xeon", "workstation"]
            ):
                category = "workstation"
            if any(x in context.lower() for x in ["embedded", "server", "epyc"]):
                continue
            for row, header in grid[len(headers) :]:
                if header or datecol >= len(row):
                    continue
                date = row[datecol]
                years = re.findall(r"\b(20\d{2})\b", date)
                if not years or any(
                    x in date.lower() for x in ["cancel", "tba", "tbd", "unreleased"]
                ):
                    skipped["no_supported_release_date"] += 1
                    continue
                year = int(years[0])
                if not 2008 <= year <= 2026:
                    continue
                if year == 2026 and "December" in date:
                    dm = re.search(r"December\s+(\d+)", date)
                    if dm and int(dm[1]) > 10:
                        continue

                # Read the selected source cell through this table’s column mapping.
                def value(i):
                    return row[i] if i is not None and i < len(row) else ""

                namecol = column(r"^(Branding|Processor (?:branding|family))")
                if namecol is not None:
                    # Branding/model headers span two columns on AMD lists.
                    brand = value(namecol)
                    model = value(namecol + 1)
                    name = (
                        brand
                        + (" " if not re.match(r"^Core i\d$", brand) else "-")
                        + model
                    )
                else:
                    modelcol = column(r"^Model(?: number| Number)?(?: /|$)")
                    name = value(modelcol)
                if not re.match(
                    r"^(?:Ryzen|Athlon|Phenom|FX-|Turion|Core |Xeon)", name
                ):
                    continue
                if any(
                    x in name
                    for x in ["Processor branding", "Branding", "Model", "MHz", "GHz"]
                ):
                    continue
                vendor = "amd" if "AMD" in page else "intel"
                # Do not conflate optional PRO branding into a benchmark match.
                name = clean(name).replace("( PRO )", "PRO option")
                corecols = [
                    i
                    for i, h in enumerate(hs)
                    if re.search(r"cores", h, re.I)
                    and not re.search("graphics|Arc|GPU|config|clock|cache", h, re.I)
                ]
                totalcol = next(
                    (
                        i
                        for i in corecols
                        if "Total" in hs[i] or hs[i].endswith("/ Threads")
                    ),
                    None,
                )
                cores = threads = None
                if totalcol is not None:
                    cores, threads = counts(value(totalcol))
                elif len(corecols) == 1:
                    cores, threads = counts(value(corecols[0]))
                # Add separate CPU core groups only when each group parsed.
                # An unknown group is not a zero-core contribution to a valid total.
                elif corecols:
                    parsed = [counts(value(i)) for i in corecols]
                    if all(c is not None for c, t in parsed):
                        cores = sum(c for c, t in parsed)
                        if all(t is not None for c, t in parsed):
                            threads = sum(t for c, t in parsed)
                if "FX_" in page:
                    cores, threads = counts(value(column("Cores / threads")))
                if cores is None:
                    m = re.search(r"\bX([2346])\b", name)
                    if m:
                        cores = int(m[1])
                separate_threads = column(r"^Threads$")
                if separate_threads is not None:
                    try:
                        threads = int(value(separate_threads))
                    except ValueError:
                        pass
                # Only CPU frequency columns, never graphics frequency or cache columns.
                freq = [
                    i
                    for i, h in enumerate(hs)
                    if re.search(r"clock|frequency", h, re.I)
                    and not re.search(r"GPU|graphics|Arc|HT clock", h, re.I)
                ]
                basecol = next(
                    (i for i in freq if re.search(r"base", hs[i], re.I)),
                    freq[0] if freq else None,
                )
                boostcols = [
                    i
                    for i in freq
                    if i != basecol
                    and re.search("boost|turbo|PBO|PB2|TVB", hs[i], re.I)
                ]
                base = number(value(basecol))
                boosts = [number(value(i)) for i in boostcols]
                boost = max([x for x in boosts if x is not None], default=None)
                socket = value(column(r"^Socket")) or None
                mem = value(column(r"^Memory support")) or None
                power = value(column(r"^TDP|^Power")) or None
                cache = value(column(r"L3 cache|Smart [Cc]ache")) or None
                entry = dict(
                    id="",
                    name=name,
                    vendor=vendor,
                    family=family,
                    category=category,
                    year=year,
                    releaseText=date,
                    cores=cores,
                    threads=threads,
                    baseGHz=base,
                    boostGHz=boost,
                    socket=socket,
                    memory=mem,
                    power=power,
                    cache=cache,
                    sourceURL="https://en.wikipedia.org/wiki/" + page,
                    sourceRevision=sources[-1]["revision"],
                )
                key = (norm(name), category, family)
                # Same marketed model may have multiple steppings. Keep earliest dated row;
                # do not average specifications or silently turn revisions into measurements.
                if key in records:
                    if records[key]["year"] <= year:
                        continue
                records[key] = entry
    result = list(records.values())
    for r in result:
        r["id"] = slug(
            r["vendor"] + "-" + r["name"] + "-" + r["category"] + "-" + r["family"]
        )
    # Family pages overlap. Prefer a row with more exact fields for same named product/category.
    dedup = {}
    for r in result:
        key = (norm(r["name"]), r["category"])
        # Prefer recorded field coverage without blending two rows together.
        # This counts available fields, not confidence; equal coverage keeps the first row.
        richness = sum(
            r[k] is not None
            for k in [
                "cores",
                "threads",
                "baseGHz",
                "boostGHz",
                "socket",
                "memory",
                "cache",
            ]
        )
        if key not in dedup or richness > dedup[key][0]:
            dedup[key] = (richness, r)
    result = [v[1] for v in dedup.values()]
    return (
        sorted(result, key=lambda r: (r["vendor"], r["year"], r["name"], r["id"])),
        sources,
        dict(skipped),
    )


# Parse cached study evidence separately from the hardware catalog so workload provenance stays attached to
# measurements.
def read_studies(folder, catalog):
    lookup = {}
    for r in catalog:
        if r["category"] in ["desktop", "workstation"]:
            lookup.setdefault(norm(r["name"]), []).append(r)
    studies = []
    measurements = []
    unmatched = []
    for filename, era in [
        ("cpu-hierarchy,4312.html.html", "2026"),
        ("cpu-hierarchy,4312-2.html.html", "legacy"),
    ]:
        soup = BeautifulSoup((folder / filename).read_text(), "html.parser")
        for ti, t in enumerate(soup.select("table")):
            h = t.find_previous(["h2", "h3"])
            title = clean(h.get_text(" ", strip=True)) if h else ""
            caption = t.find("caption")
            ct = clean(caption.get_text(" ", strip=True)) if caption else ""
            grid = table_grid(t)
            if not grid:
                continue
            # Import only numerical normalized ranking tables with an identified workload.
            scope = (ct + " " + title).lower()
            if "gaming" in scope and "integrated" not in scope:
                mode = "gaming"
                method = "Controlled-GPU gaming suite"
            elif "multi-thread" in scope:
                mode = "compute"
                method = "Multi-thread application suite"
            elif "single-thread" in scope:
                mode = "compute"
                method = "Single-thread application suite"
            else:
                continue
            header = " ".join(" ".join(v) for v, h in grid[:3])
            if not any("%" in " ".join(v) for v, h in grid):
                continue
            sid = f"{era}-{mode}-{ti}"
            url = "https://www.tomshardware.com/reviews/" + filename.removesuffix(
                ".html"
            )
            # filename is original basename + .html, e.g. cpu-hierarchy,4312.html.html.
            url = "https://www.tomshardware.com/reviews/" + filename[:-5]
            headers = grid[0][0]
            scorecol = next(
                (i for i, h in enumerate(headers) if "1080p Gaming Score" in h), 1
            )
            conditions = (
                "1080p gaming percentage column only."
                if mode == "gaming"
                else "Application-suite percentage column only; not a universal compute rating."
            )
            study = dict(
                id=sid,
                mode=mode,
                title=(ct or title),
                unit="Index",
                sourceURL=url,
                notes=method
                + ". "
                + conditions
                + " Source-normalized percentages, not FPS. Multi-configuration slash entries and ambiguous names are omitted. Reference and test conditions belong only to this suite. Older and newer suites are not directly comparable.",
                snapshotDate=DATE,
                kind=(
                    "single"
                    if "single" in scope
                    else ("multi" if mode == "compute" else "gaming")
                ),
            )
            own = []
            for row, isheader in grid:
                if isheader or len(row) < 2:
                    continue
                # Legacy tables sometimes list multiple test columns; keep each study separate.
                if scorecol >= len(row) or not re.fullmatch(
                    r"\d+(?:\.\d+)?%", row[scorecol]
                ):
                    continue
                name = re.sub(r"\s*\([^)]*\)", "", row[0]).strip()
                name = re.sub(r"^\$[\d,.]+\s*[-–]\s*", "", name)
                # A normalized name must resolve to exactly one eligible record.
                # Ambiguous variants stay unmatched rather than all receiving one score.
                rs = lookup.get(norm(name), [])
                if len(rs) != 1:
                    unmatched.append(dict(study=sid, name=name))
                    continue
                r = rs[0]
                value = float(row[scorecol].rstrip("%"))
                if value <= 0:
                    continue
                own.append(
                    dict(
                        id=sid + "-" + r["id"],
                        cpuID=r["id"],
                        studyID=sid,
                        value=value,
                        estimated=0,
                        method=method
                        + ". Published normalized input. Source row: "
                        + row[0]
                        + ". "
                        + conditions,
                        anchorLowID=None,
                        anchorHighID=None,
                    )
                )
            if own:
                studies.append(study)
                measurements += own
    return studies, measurements, unmatched


# Fill only eligible gaps using the documented matching and anchor rules, marking every generated result as
# estimated.
def interpolate(catalog, studies, measurements):
    byid = {r["id"]: r for r in catalog}
    est = []
    for study in studies:
        # main passes source measurements here. Accumulate estimates in a separate
        # list so this pass's predictions cannot become anchors for later predictions.
        measured = [m for m in measurements if m["studyID"] == study["id"]]
        measuredids = {m["cpuID"] for m in measured}

        # Read the supported frequency coordinate used by this study’s interpolation rule.
        def feature(r):
            if not r["cores"] or not r["threads"] or not r["cache"]:
                return None
            # Core/thread counts and cache specifications are held constant by group().
            # Use one recorded clock coordinate, without inventing cross-core scaling.
            return r["baseGHz"] if study["kind"] == "multi" else r["boostGHz"]

        # Build the peer-group key so unrelated CPU configurations do not become interpolation anchors.
        # Mirror CPURecord.matchesInterpolationConfiguration in the app loader.
        # The loader independently rejects estimates that violate this peer grouping.
        def group(r):
            return (
                r["vendor"],
                r["family"],
                r["category"],
                r["cores"],
                r["threads"],
                re.sub(r"\s+", "", r["cache"] or "").casefold(),
                "3d" if re.search("X3D", r["name"], re.I) else "standard",
            )

        for r in catalog:
            if r["id"] in measuredids:
                continue
            x = feature(r)
            if x is None:
                continue
            peers = [
                (feature(byid[m["cpuID"]]), m)
                for m in measured
                if group(byid[m["cpuID"]]) == group(r)
                and feature(byid[m["cpuID"]]) is not None
            ]
            # An exact coordinate or duplicate bounding coordinate makes this
            # one-dimensional interpolation ambiguous. Keep the CPU unrated.
            if any(p == x for p, _ in peers):
                continue
            # Nearest lower and higher coordinates bracket the target. Requiring
            # both sides prevents a plausible-looking extrapolation past measured data.
            below = sorted(
                [(p, m) for p, m in peers if p < x], key=lambda a: a[0], reverse=True
            )
            above = sorted([(p, m) for p, m in peers if p > x], key=lambda a: a[0])
            if not below or not above:
                continue
            a, lo = below[0]
            b, hi = above[0]
            if sum(p == a for p, _ in peers) != 1 or sum(p == b for p, _ in peers) != 1:
                continue
            # Avoid crossing an inverted measured trend. No extrapolation or zero filling.
            if b <= a or hi["value"] < lo["value"]:
                continue
            # Scale the anchor-score difference by x's fraction of the clock gap.
            # This interpolates a study-relative index; it does not predict measured FPS.
            v = lo["value"] + (hi["value"] - lo["value"]) * (x - a) / (b - a)
            if not 0 < v:
                continue
            formula = "baseGHz" if study["kind"] == "multi" else "boostGHz"
            method = f'Linear interpolation using {formula}; x={x:.6g}, anchors {byid[lo["cpuID"]]["name"]} ({a:.6g}, {lo["value"]:g}) and {byid[hi["cpuID"]]["name"]} ({b:.6g}, {hi["value"]:g}). Same vendor/family/category/core count/thread count/cache specification and X3D class. Heuristic only; power, hybrid cores, memory and software can invalidate the estimate. Exact and duplicate bounding coordinates are left unrated.'
            est.append(
                dict(
                    id=study["id"] + "-" + r["id"],
                    cpuID=r["id"],
                    studyID=study["id"],
                    value=round(v, 2),
                    estimated=1,
                    method=method,
                    anchorLowID=lo["id"],
                    anchorHighID=hi["id"],
                )
            )
    return est


# Parse explicit input/output arguments, prepare the snapshot, and write the maintenance artifact after
# validation.
def main():
    p = argparse.ArgumentParser()
    p.add_argument("--sources", type=Path, required=True)
    p.add_argument("--output", type=Path, required=True)
    p.add_argument("--report", type=Path, required=True)
    args = p.parse_args()
    catalog, sources, skipped = read_catalog(args.sources)
    studies, measurements, unmatched = read_studies(args.sources, catalog)
    estimates = interpolate(catalog, studies, measurements)
    assert (
        catalog and studies and estimates
    ), "Refuse empty data or missing interpolation coverage"
    assert len(set(r["id"] for r in catalog)) == len(catalog)
    for f in ["cpu-hierarchy,4312.html.html", "cpu-hierarchy,4312-2.html.html"]:
        raw = (args.sources / f).read_bytes()
        sources.append(
            dict(
                url="https://www.tomshardware.com/reviews/" + f[:-5],
                sha256=hashlib.sha256(raw).hexdigest(),
                revision=None,
            )
        )
    args.output.parent.mkdir(parents=True, exist_ok=True)
    if args.output.exists():
        args.output.unlink()
    db = sqlite3.connect(args.output)
    db.execute("PRAGMA user_version=1")
    db.execute("PRAGMA foreign_keys=ON")
    db.executescript(
        """CREATE TABLE cpu(id TEXT PRIMARY KEY, name TEXT NOT NULL, vendor TEXT NOT NULL CHECK(vendor IN ('amd','intel')),family TEXT NOT NULL,category TEXT NOT NULL,year INTEGER NOT NULL CHECK(year BETWEEN 2008 AND 2026),releaseText TEXT NOT NULL,cores INTEGER,threads INTEGER,baseGHz REAL,boostGHz REAL,socket TEXT,memory TEXT,power TEXT,cache TEXT,sourceURL TEXT NOT NULL,sourceRevision TEXT);
 CREATE TABLE study(id TEXT PRIMARY KEY,mode TEXT NOT NULL,title TEXT NOT NULL,unit TEXT NOT NULL,sourceURL TEXT NOT NULL,notes TEXT NOT NULL,snapshotDate TEXT NOT NULL,kind TEXT NOT NULL);
 CREATE TABLE measurement(id TEXT PRIMARY KEY,cpuID TEXT NOT NULL REFERENCES cpu(id),studyID TEXT NOT NULL REFERENCES study(id),value REAL NOT NULL CHECK(value>0),estimated INTEGER NOT NULL CHECK(estimated IN (0,1)),method TEXT NOT NULL,anchorLowID TEXT REFERENCES measurement(id),anchorHighID TEXT REFERENCES measurement(id),UNIQUE(cpuID,studyID));
 CREATE TABLE source(url TEXT PRIMARY KEY,sha256 TEXT NOT NULL,revision TEXT);
 CREATE TABLE metadata(key TEXT PRIMARY KEY,value TEXT NOT NULL);
 CREATE INDEX measurement_study ON measurement(studyID);
 """
    )
    # Insert source measurements before estimates because anchor foreign keys
    # reference those measured rows. The app validates their stronger domain rules too.
    for table, rows in [
        ("cpu", catalog),
        ("study", studies),
        ("measurement", measurements + estimates),
        ("source", sources),
    ]:
        for r in rows:
            db.execute(
                f'INSERT INTO {table}({",".join(r)}) VALUES ({",".join("?" for _ in r)})',
                list(r.values()),
            )
    db.execute("INSERT INTO metadata VALUES (?,?)", ("snapshot", DATE))
    db.execute(
        "INSERT INTO metadata VALUES (?,?)",
        (
            "coverage",
            "Wikipedia-table import; mainstream desktop/mobile and workstation families, not every SKU. Unknown/unreleased dates omitted; no server/embedded completeness claimed.",
        ),
    )
    db.commit()
    assert db.execute("PRAGMA integrity_check").fetchone() == ("ok",)
    assert not db.execute("PRAGMA foreign_key_check").fetchall()
    db.execute("VACUUM")
    db.close()
    # Track exact source bytes with a digest; a familiar filename alone does not establish provenance.
    report = dict(
        date=DATE,
        catalogCount=len(catalog),
        byVendor=dict(Counter(r["vendor"] for r in catalog)),
        byYear=dict(sorted(Counter(r["year"] for r in catalog).items())),
        byCategory=dict(Counter(r["category"] for r in catalog)),
        studies=studies,
        measured=len(measurements),
        estimates=len(estimates),
        unmatchedBenchmarkRows=unmatched,
        skipped=skipped,
        sources=sources,
        sqliteSHA256=hashlib.sha256(args.output.read_bytes()).hexdigest(),
    )
    args.report.write_text(json.dumps(report, indent=2))
    print(
        json.dumps(
            {
                k: v
                for k, v in report.items()
                if k not in ["sources", "unmatchedBenchmarkRows", "studies"]
            },
            indent=2,
        )
    )


if __name__ == "__main__":
    main()
