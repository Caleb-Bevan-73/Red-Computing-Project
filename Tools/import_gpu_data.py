#!/usr/bin/env python3
# Maintenance tooling only: the Swift app consumes its prepared resources and does not execute this module.
# Maintenance inputs and outputs are separate from the app’s offline resource-reading path.
"""Rebuild bundled GPU data from pinned catalog and attributed benchmark sources.

Usage: python3 Tools/import_gpu_data.py --cache /tmp/red-gpu-import
Measured results are preserved. Explicitly labeled raster estimates use documented specification assumptions.
"""
import argparse
import collections
import hashlib
import html
import json
import re
from gpu_sqlite import write_database
from gpu_estimates import add_estimates
from gpu_average import add_raster_average
from gpu_mobile_workstation import extend_mobile_workstation
import urllib.request
from html.parser import HTMLParser
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / 'Red Computing' / 'Models'
REVISION = '8c6d6d459f7a32ccea0f00eba926e6902f017672'
CATALOG_URL = f'https://huggingface.co/datasets/Jr23xd23/gpu-database/resolve/{REVISION}/data/all-gpus.json'
TOM = 'https://www.tomshardware.com/reviews/gpu-hierarchy,4388'
AVATAR = 'https://www.tomshardware.com/pc-components/gpus/testing-gpus-with-amd-fsr3-and-avatar-frontiers-of-pandora-16-graphics-cards-and-hundreds-of-benchmarks'
REVIEW = 'https://www.tomshardware.com/pc-components/gpus/nvidia-geforce-rtx-5090-review/7'
SPEC = 'https://www.spec.org/gwpg/gpc.data/viewperf15/summary.html'
NOTEBOOK = 'https://www.notebookcheck.net/Mobile-Graphics-Cards-Benchmark-List.844.0.html'


# Collect source HTML table cells for the explicit parsing rules used by this importer.
class Tables(HTMLParser):
    # Initialize per-document table extraction state before the HTML parser receives input.
    # Collect table cells as plain text; source-specific interpretation happens
    # later so this parser does not guess which column represents a GPU score.
    def __init__(self):
        super().__init__()
        self.tables, self.table, self.row, self.cell = [], None, None, None

    # Track table and cell boundaries encountered in the cached or downloaded source HTML.
    def handle_starttag(self, tag, attrs):
        if tag == 'table':
            self.table = []
        if self.table is not None:
            if tag == 'tr':
                self.row = []
            if tag in ('td', 'th'):
                self.cell = ''
            if tag == 'br' and self.cell is not None:
                self.cell += ' / '

    # Retain text belonging to the current source table cell.
    def handle_data(self, data):
        if self.cell is not None:
            self.cell += data

    # Finalize accumulated table/cell text at the corresponding closing tag.
    def handle_endtag(self, tag):
        if tag in ('td', 'th') and self.cell is not None:
            if self.row is not None:
                self.row.append(' '.join(self.cell.split()))
            self.cell = None
        if tag == 'tr' and self.row is not None:
            if self.table is not None:
                self.table.append(self.row)
            self.row = None
        if tag == 'table' and self.table is not None:
            self.tables.append(self.table)
            self.table = None


# Normalize a source name into the importer’s explicit matching representation.
def key(name):
    # Only typography/vendor prefixes are normalized. Variant suffixes survive.
    name = re.sub(r'^(Nvidia |AMD |Intel )', '', name, flags=re.I)
    name = re.sub(r'^(GeForce |Radeon )', '', name, flags=re.I)
    return re.sub(r'\s+', '', name).casefold()


# Coordinate the maintenance import, estimates, notices, and final database artifact from explicit
# command-line arguments.
def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--cache', type=Path, default=Path('/tmp/red-gpu-import'))
    args = parser.parse_args()
    args.cache.mkdir(parents=True, exist_ok=True)
    provenance = []

    # Use the maintenance cache or fetch the requested public source; this network helper is never part of
    # app runtime.
    def fetch(name, url):
        # Reuse cached bytes and record their hashes for provenance. Published
        # benchmark pages can change even when their URLs remain the same.
        path = args.cache / name
        if not path.exists():
            with urllib.request.urlopen(url, timeout=45) as response:
                path.write_bytes(response.read())
        raw = path.read_bytes()
        provenance.append({'file': name, 'url': url, 'sha256': hashlib.sha256(raw).hexdigest()})
        return raw.decode()

    # Parse source HTML into the table representation used by the importer’s supported extraction rules.
    def tables(name, url):
        p = Tables()
        p.feed(fetch(name, url))
        return p.tables

    raw = json.loads(fetch('catalog.json', CATALOG_URL))
    catalog = []
    excluded = collections.Counter()
    for g in raw:
        name, vendor, date = g['name'], g['vendor'], g.get('releaseDate', '')
        if vendor not in ('amd', 'nvidia', 'intel') or not ('2008-01-01' <= date <= '2026-12-04'):
            excluded['vendor_or_date'] += 1
            continue
        if vendor == 'intel' and not name.startswith('Arc '):
            excluded['pre_arc'] += 1
            continue
        if not re.match(r'(GeForce|Radeon|Mobility|Quadro|FirePro|FireGL|FireMV|FireStream|NVS|RTX |T(?:400|600|1000)\b|TITAN|Titan|Arc )', name) or any(s in name for s in ('Instinct', 'Embedded')):
            excluded['non_pc_or_accelerator'] += 1
            continue
        # The upstream catalog lists this unlaunched desktop name; exclude it.
        if name == 'Arc A350':
            excluded['unlaunched'] += 1
            continue
        workstation = bool(re.search(r'Quadro|FirePro|FireGL|FireMV|FireStream|\bNVS\b|\bPRO\b|\bPro\b|^RTX |^T(?:400|600|1000)\b', name))
        mobile = bool(re.search(r'Mobile|Mobility|Laptop|Max-Q|\dM\b|\dMX\b|\bMX\d|\b[MKWP]\d{3,4}M\b|FirePro M\d|Radeon.*\bM\d|Radeon RX \d+S\b', name)) or g.get('slot') == 'MXM Module' or 'Mobile' in g.get('generation','')
        # Blackwell's desktop professional Max-Q card is not a laptop GPU.
        if 'RTX PRO 6000' in name:
            mobile = False
        category = 'workstation' if workstation else ('laptop' if mobile else 'desktop')
        catalog.append(dict(id=g['id'], name=name, vendor=vendor, architecture=g.get('architecture', 'Unknown'),
                            category=category, mobile=mobile, year=int(date[:4]),
                            memoryGB=g.get('memorySize'), memoryType=g.get('memoryType'), powerW=g.get('tdp'),
                            sourceURL=g['url']))

    # Explicit model aliases only; never transfer a desktop score to a laptop,
    # workstation, OEM, Max-Q, different VRAM size, or silicon revision.
    aliases = {
        'RTX 3060 12GB': 'GeForce RTX 3060 12 GB',
        'RTX 3060': 'GeForce RTX 3060 12 GB',
        'RTX 3050': 'GeForce RTX 3050 8 GB',
        'RTX 4060 Ti 8GB': 'GeForce RTX 4060 Ti 8 GB',
        'RTX 4060 Ti': 'GeForce RTX 4060 Ti 8 GB',
        'Arc A770 16GB': 'Arc A770',
        'Arc A770 8GB': 'Arc A770 8 GB',
        'RTX 2060': 'GeForce RTX 2060',
        'GTX 1650': 'GeForce GTX 1650',
        'GTX 1650 GDDR6': 'GeForce GTX 1650 GDDR6',
        'GTX Titan X (Maxwell)': 'GeForce GTX TITAN X',
        'Titan Xp': 'TITAN Xp',
        'Titan V': 'TITAN V',
        'Titan RTX': 'TITAN RTX',
        'RX Vega 64': 'Radeon RX Vega 64',
        'RX Vega 56': 'Radeon RX Vega 56',
        'RX 580 8GB': 'Radeon RX 580',
        'RX 570 4GB': 'Radeon RX 570',
        'RX 560 4GB': 'Radeon RX 560',
        'RX 550 4GB': 'Radeon RX 550 4 GB 640SP',
        'RX 5500 XT 8GB': 'Radeon RX 5500 XT 8 GB',
        'RX 5500 XT 4GB': 'Radeon RX 5500 XT',
        'RX 6700 10GB': 'Radeon RX 6700',
        'GTX 1050': 'GeForce GTX 1050',
        'GTX 1060 6GB': 'GeForce GTX 1060 6 GB',
        'RTX 3080 10GB': 'GeForce RTX 3080',
        'RTX 3070 Ti': 'GeForce RTX 3070 Ti',
        'RTX 4070 GDDR6X': 'GeForce RTX 4070',
    }

    # A separately documented VRAM variant missing from the upstream catalog.
    base = next(g for g in catalog if g['name'] == 'Arc A770')
    catalog.append(dict(base, id='intel-arc-a770-8gb', name='Arc A770 8 GB', memoryGB=8,
                        sourceURL='https://www.intel.com/content/www/us/en/products/sku/229151/intel-arc-a770-graphics/specifications.html'))
    base = next(g for g in catalog if g['name'] == 'Radeon RX 5500 XT')
    catalog.append(dict(base, id='amd-radeon-rx-5500-xt-8gb', name='Radeon RX 5500 XT 8 GB', memoryGB=8,
                        sourceURL=TOM+'-2.html'))
    base = next(g for g in catalog if g['name'] == 'Radeon RX 550 640SP')
    catalog.append(dict(base, id='amd-radeon-rx-550-4gb-640sp', name='Radeon RX 550 4 GB 640SP', memoryGB=4,
                        sourceURL=TOM+'-2.html'))
    by_key = {key(g['name']): g for g in catalog}
    failures = []

    # Resolve a supported source label to its catalog record using the importer’s declared matching policy.
    def resolve(name):
        # Match explicit aliases and normalized names only. Unresolved identities
        # accumulate for the final failure instead of borrowing a similar GPU's score.
        normalized = re.sub(r'^(Nvidia |AMD |Intel |GeForce |Radeon )', '', name, flags=re.I)
        normalized = re.sub(r'^(GeForce |Radeon )', '', normalized, flags=re.I)
        target = aliases.get(normalized, name)
        result = by_key.get(key(target))
        if result is None:
            failures.append(name)
        return result

    studies, measurements = [], []

    # Append the study metadata that explains a distinct benchmark context.
    def study(id, mode, title, unit, source, notes, resolutions, configurations, date):
        studies.append(dict(id=id, mode=mode, title=title, unit=unit, sourceURL=source,
                            notes=notes, resolutions=resolutions, configurations=configurations, published=date))

    # Append one measurement with its product/study identity and the conditions needed to interpret the
    # score.
    def measure(study_id, name, value, resolution='', configuration='Standard', context='', low=None, source=None):
        # Pre-Arc Intel and CPU-specific integrated AMD measurements are outside
        # this discrete-GPU benchmark import. Do not alias different APUs together.
        if study_id.startswith('raster-') and any(s in name for s in ['Iris Plus', 'Iris Xe', 'UHD Graphics', 'Vega 11 (', 'Vega 7 (', 'Vega 8 (']):
            return
        gpu = resolve(name)
        if gpu is None:
            return
        # The sequence suffix distinguishes separate tested systems with matching
        # GPU/test/settings. It is stable only for a fixed source and import order.
        measurements.append(dict(id=f'{study_id}:{gpu["id"]}:{resolution}:{configuration}:{len(measurements)}',
                                 gpuID=gpu['id'], studyID=study_id, value=float(value), resolution=resolution,
                                 configuration=configuration, context=context, low=low, sourceURL=source))

    study('raster-2022', 'raster', 'Tom’s Hardware · 2022–2024 raster suite', 'FPS', TOM+'-2.html',
          'Eight-game geometric mean; Core i9-12900K; Ultra or 1080p Medium preset. Native rendering, no RT. A separate historical testbed, not normalized to 2026.',
          ['1080p','1080p Medium','1440p','4K'], ['Standard'], '2022–2024 archive')
    for row in tables('raster-2022.html', TOM+'-2.html')[0][1:]:
        for res, cell in zip(['1080p','1080p Medium','1440p','4K'], row[1:5]):
            match = re.search(r'\(([\d.]+)\s*fps\)',cell)
            if match:
                measure('raster-2022', row[0], match.group(1), res)

    study('raster-current', 'raster', 'Tom’s Hardware · 2026 published raster table', 'FPS', TOM+'.html',
          'This 11-game native raster suite uses a Ryzen 7 9800X3D. Keep it separate from the older suite. The published 1440p table lists RX 6650 XT at 38.0 FPS and RX 6600 XT at 40.7 FPS; that ordering differs from the historical suite. These are the source’s values, not a universal ranking. Retrieved December 5, 2026.',
          ['1080p','1440p','4K'], ['Standard'], '2026; checked 2026-12-05')
    current = tables('raster-current-20261205.html', TOM+'.html')[0]
    assert current[0] == ['Graphics Card', 'MSRP', '1080p Ultra', '1440p Ultra', '4K Ultra']
    for row in current[1:]:
        for res, cell in zip(['1080p','1440p','4K'], row[2:5]):
            match = re.search(r'\(([\d.]+)\)',cell)
            if match:
                measure('raster-current', row[0], match.group(1), res)

    b580_url = 'https://www.tomshardware.com/pc-components/gpus/intel-arc-b580-review-the-new-usd249-gpu-champion-has-arrived/4'
    fetch('b580-review.html', b580_url)
    study('raster-b580', 'raster', '17-game raster average · Arc launch review', 'FPS', b580_url,
          '17-game geometric mean, Ultra presets. Standard testbed rows only; the separate B580 13900K retest is excluded to avoid duplicate weighting. Transcribed from published charts.',
          ['1080p','1440p','4K'], ['Standard'], '2024-12')
    for name, values in [
        ('Arc B580', [58.1,43.9,25.3]), ('Arc A770 16GB', [48.3,37.2,22.3]),
        ('Arc A750', [41.9,31.7,17.4]), ('RTX 4060', [57.9,40.4,17.4]),
        ('RX 7600 XT', [58.6,42.3,22.6]), ('RX 7600', [46.1,30.1,14.1])]:
        for resolution, value in zip(['1080p','1440p','4K'], values):
            measure('raster-b580', name, value, resolution)

    study('raster-2020', 'raster', 'Tom’s Hardware · 2020–2021 relative index', 'Index', TOM+'-3.html',
          'Historical nine-game raster suite on Core i9-9900K. Published aggregate relative score: RTX 3090 = 100. This is not FPS and has no single selectable resolution. No conversion to newer suites.',
          [], ['Standard'], '2020–2021 archive')
    for row in tables('raster-2020.html', TOM+'-3.html')[0][1:]:
        if re.fullmatch(r'[\d.]+%', row[1]):
            measure('raster-2020', row[0], row[1][:-1])

    study('avatar-2023', 'enhanced', 'Avatar: Frontiers of Pandora · FSR 3', 'FPS', AVATAR,
          '2560×1440 Ultra, including the game’s DXR effects; Core i9-13900K. Native, FSR 3 Quality, and FSR 3 Quality + frame generation were measured separately on the same GPUs. FG values are displayed FPS, not input responsiveness. No DLSS/XeSS result is inferred. Historical game/driver snapshot.',
          ['1440p'], ['Native','FSR 3 Quality','FSR 3 Quality + FG'], '2023-12')
    # Transcribed average FPS and 1% lows from the three source charts.
    avatar = [
        ('RTX 4090',104.9,86,152.2,112,214.2,120),
        ('RTX 4080',76.1,63,112.4,85,177.6,101),
        ('RX 7900 XTX',70.5,60,100.7,82,186.7,133),
        ('RTX 4070 Ti',64.7,56,102.6,78,158.8,94),
        ('RX 7900 XT',62.2,53,92.2,76,172.7,129),
        ('RTX 3080',50.2,43,76.9,57,122.6,71),
        ('RTX 4070',49.1,43,79.8,65,129.4,75),
        ('RX 6800 XT',46.6,41,72.8,60,131.2,98),
        ('RX 7800 XT',45.5,40,68.6,56,128.9,96),
        ('RX 7700 XT',40.6,35,61.5,51,113.9,86),
        ('RTX 4060 Ti',38.3,34,61.4,47,100.7,47),
        ('RTX 4060 Ti 16GB',37.3,32,61.9,51,105.9,73),
        ('RTX 4060',30.2,26,47.8,40,81.3,55),
        ('Arc A770 16GB',25.8,23,37.2,30,65.8,40),
        ('RX 7600',25.8,23,39.3,28,70.1,55),
        ('Arc A750',22.8,18,33.9,27,58.0,29),
    ]
    for row in avatar:
        # Each setting contributes adjacent average/1%-low columns. Stepping by
        # two preserves that pairing instead of treating lows as another setting.
        for i, config in enumerate(['Native','FSR 3 Quality','FSR 3 Quality + FG']):
            measure('avatar-2023', row[0], row[1+i*2], '1440p', config, low=row[2+i*2])

    dlss_source = 'https://www.tomshardware.com/pc-components/gpus/nvidia-dlss4-mfg-and-full-ray-tracing-tested-on-rtx-5090-and-rtx-5080'
    dlss_modes = ['DLSS Quality', 'DLSS Quality + FG 2×', 'DLSS Quality + MFG 3×', 'DLSS Quality + MFG 4×']
    study('cyberpunk-dlss4', 'enhanced', 'Cyberpunk 2077 · DLSS 4 / MFG', 'FPS', dlss_source,
          '3840×2160 RT Overdrive, Quality upscaling, Transformer model and Ray Reconstruction. RTX 40-series uses frame generation; RTX 50-series uses the tested MFG settings. FPS includes generated frames, not latency. NVIDIA results only: the source’s AMD settings differ in image reconstruction. Historical 2025 test; untested combinations remain missing.',
          ['4K'], dlss_modes, '2025')
    # Average and 1% low values transcribed from the source’s 4K charts:
    # FFs3djJs68MaSFzQG8hmG6.png and bXc7LTkrqLoab7n4NWMVN6.png.
    for name, results in [
        ('RTX 5090', [(59.0,49),(107.5,74),(153.7,100),(194.9,120)]),
        ('RTX 5080', [(36.2,29),(66.3,51),(95.4,68),(122.2,82)]),
        ('RTX 4090', [(43.0,37),(81.5,65)]),
        ('RTX 4080 Super', [(32.4,27),(59.8,49)])
    ]:
        for config, (average, low) in zip(dlss_modes, results):
            measure('cyberpunk-dlss4', name, average, '4K', config, low=low)

    study('blender-43', 'blender', 'Blender 4.3.0 · Cycles geometric mean', 'Score', REVIEW,
          'Tom’s Hardware RTX 5090 review; geometric mean of Blender scene scores. NVIDIA OptiX / AMD HIP, fastest tested backend. This aggregate differs from Blender Open Data’s summed score. Four measured GPUs; no extrapolation to other models.',
          [], ['Standard'], '2025-01-23')
    study('mlperf-05', 'ai', 'MLPerf Client 0.5 · Llama 2 7B', 'tokens/s', REVIEW,
          'Tom’s Hardware; geometric mean generation throughput across four Llama 2 7B tasks, DirectML for these AMD/NVIDIA GPUs. This measures generation, not time to first token, model capacity, or all AI workloads.',
          [], ['Standard'], '2025-01-23')
    for name, blender, ai in [('RTX 5090',4759.5,246.76),('RTX 4090',3516.1,177.11),('RTX 4080 Super',2709.6,136.57),('RX 7900 XTX',1326,126.62)]:
        measure('blender-43', name, blender)
        measure('mlperf-05', name, ai)

    # SPEC results are system measurements. Preserve each system instead of
    # collapsing differing laptop TGPs/CPUs into a purported universal GPU score.
    spec_tables = tables('specviewperf15.html', SPEC)
    spec_aliases = {
        'NVIDIA RTX 6000 Ada Generation':'RTX 6000 Ada Generation',
        'NVIDIA RTX 4000 SFF Ada Generation':'RTX 4000 SFF Ada Generation',
        'NVIDIA RTX 5000 Ada Generation Laptop GPU':'RTX 5000 Mobile Ada Generation',
        'NVIDIA RTX 3500 Ada Generation Laptop GPU':'RTX 3500 Mobile Ada Generation',
        'NVIDIA RTX 4000 Ada Generation':'RTX 4000 Ada Generation',
        'NVIDIA RTX 5000 Ada Generation':'RTX 5000 Ada Generation',
        'NVIDIA RTX PRO 6000 Blackwell Workstation Edition':'RTX PRO 6000 Blackwell',
        'NVIDIA RTX PRO 5000 Blackwell':'RTX PRO 5000 Blackwell',
        'AMD Radeon AI PRO R9700':'Radeon AI PRO R9700',
        'AMD Radeon(TM) 8060S Graphics':'Radeon 8060S',
    }
    for table in spec_tables:
        for row in table:
            if len(row) < 21 or not re.fullmatch(r'15\..*',row[8]):
                continue
            graphics, version = row[2], row[8]
            name = next((v for k,v in spec_aliases.items() if k in graphics and ('Laptop' not in graphics or 'Laptop' in k)),None)
            if name is None:
                # Preserve newly published mobile pro models with primary SPEC
                # identity, but no inferred VRAM, architecture, or launch year.
                match = re.search(r'NVIDIA (RTX PRO \d+ Blackwell Generation Laptop GPU)',graphics)
                if not match:
                    continue
                name = match.group(1)
                if key(name) not in by_key:
                    g = dict(id='spec-'+re.sub(r'[^a-z0-9]+','-',name.lower()),name=name,vendor='nvidia',
                             architecture='Blackwell',category='workstation',mobile=True,year=None,
                             memoryGB=None,memoryType=None,powerW=None,sourceURL=SPEC)
                    catalog.append(g)
                    by_key[key(name)] = g
            for index, workload in [(12,'CATIA'),(13,'Creo'),(19,'SolidWorks')]:
                if not re.fullmatch(r'[\d.]+',row[index]):
                    continue
                sid = f'spec-{version}-{workload.lower()}'
                if not any(s['id']==sid for s in studies):
                    study(sid,'cad',f'SPECviewperf {version} · {workload}','Score',SPEC,
                          'Official submitted system results, including desktop and mobile workstations. CPU, drivers, cooling and laptop power limits affect scores. Each point identifies the tested system; no averaging across systems. Only this exact SPEC version and viewset are compared.',
                          ['1080p','4K'],['Standard'],'SPEC results archive')
                resolution = '4K' if row[6]=='4K' else '1080p'
                measure(sid,name,row[index],resolution,context=f'{row[0]} · {row[1]} · {row[7]} · {row[4]}',source=SPEC)

    # These are model-family medians across tested machines, never measurements
    # of a particular VRAM/TGP variant. Source filters supply device categories.
    notebook_query = '?id=0&archive=0&multiplegpus=1&gpubenchmarks=1&professional=0&deskornote='
    notebook_html = fetch('notebookcheck.html', NOTEBOOK+notebook_query+'4')
    mobile_html = fetch('notebookcheck-mobile.html', NOTEBOOK+notebook_query+'0')
    pro_html = fetch('notebookcheck-pro.html', NOTEBOOK+'?id=0&archive=0&multiplegpus=1&gpubenchmarks=1&professional=1&deskornote=4')
    study('timespy-aggregate', 'raster', '3DMark Time Spy Graphics · tested model families', 'Graphics score',
          NOTEBOOK+notebook_query+'4',
          'Notebookcheck median Time Spy Graphics scores across reviewed systems. Synthetic DX12 raster test, not game FPS. These separate model-family entries can combine laptop TGP, cooling, driver and memory configurations; they are not scores for individual variants. No ray tracing, upscaling or frame generation. Compare only within this suite.',
          [], ['Standard'], 'Snapshot 2026-12-04')
    for row in re.findall(r'<tr\b[^>]*>(.*?)</tr>', notebook_html, re.S):
        name_match = re.search(r'<td class="specs fullname"><a href="([^"]+)">([^<]+)</a>',row)
        value_match = re.search(r'<span class="bl_med_val_201_1067">([\d.]+)</span>(?:<sup>n(\d+)</sup>)?',row)
        if not name_match or not value_match:
            continue
        url, name = name_match[1], html.unescape(name_match[2])
        if not (name.startswith(('NVIDIA ', 'AMD ', 'ATI ')) or name.startswith('Intel Arc ')):
            continue
        vendor = 'nvidia' if name.startswith('NVIDIA') else ('intel' if name.startswith('Intel') else 'amd')
        mobile, pro = url in mobile_html, url in pro_html
        arch = re.search(r'<td class="specs sorttable_codename">([^<]*)</td>',row)
        identity = re.search(r'\.(\d+)\.0\.html',url)
        assert identity, url
        # A separate identity prevents a mixed-system median from masquerading as
        # a measurement of an exact catalog memory/power variant with a similar name.
        gid = 'notebookcheck-'+identity[1]
        aggregate_name = name+' (tested model family)'
        original_name = re.sub(r'^(NVIDIA |AMD |ATI |Intel )','',name)
        original_name = original_name.replace(' Laptop GPU',' Mobile').replace(' (Laptop)',' Mobile')
        existing = by_key.get(key(original_name))
        g = dict(id=gid,name=aggregate_name,vendor=vendor,architecture=html.unescape(arch[1]) if arch else 'Unknown',
                 category='workstation' if pro else ('laptop' if mobile else 'desktop'),mobile=mobile,
                 year=existing['year'] if existing else None,memoryGB=None,memoryType=None,powerW=None,
                 sourceURL=url,aggregate=True)
        catalog.append(g)
        by_key[key(aggregate_name)] = g
        count = value_match[2]
        context = ('Median of '+count+' results' if count else 'Published median; sample count not supplied')+' · mixed tested systems/configurations'
        measure('timespy-aggregate',aggregate_name,value_match[1],context=context,source=url)

    assert not failures, 'Unresolved GPU identities (add explicit verified aliases): '+str(sorted(set(failures)))
    ids = {g['id'] for g in catalog}
    assert len(ids)==len(catalog)
    assert all(m['gpuID'] in ids and m['value']>0 for m in measurements)
    estimate_validation = add_estimates(catalog, measurements, raw)
    # Order matters: form the desktop relative index before extending it with
    # separately labeled mobile/workstation projections.
    add_raster_average(catalog, studies, measurements)
    extend_mobile_workstation(catalog, measurements, raw)
    write_database(OUTPUT / 'GPUData.sqlite', sorted(catalog,key=lambda g:(g['vendor'],g['name'])), studies, measurements)
    license_text = fetch('LICENSE', f'https://huggingface.co/datasets/Jr23xd23/gpu-database/resolve/{REVISION}/LICENSE')
    notice = f'''GPU DATA SOURCES — retrieved 2026-12-04

Catalog: Jr23xd23 / RightNow GPU Database, revision {REVISION}.
{CATALOG_URL}
Upstream: TechPowerUp GPU Database via painebenjamin/dbgpu (MIT).
Adaptations: date/vendor/PC-product filtering, year-only dates, normalized field names,
inferred category from product naming, explicit benchmark identity mapping.
Catalog coverage is not an assertion that every OEM/AIB SKU, TGP or VRAM variant
is present or independently verified. Dates in the upstream data can be approximate.
Desktop/laptop/workstation categories are separate; mobile workstations are under
Workstation. Integrated PC graphics may be included; console/server parts excluded.
Catalog facts are not benchmark measurements. Raster estimates are labeled, with per-record methods. Missing scores are unknown, never 0.

Benchmarks: factual numeric results from Tom’s Hardware, SPEC and Notebookcheck, with links,
test conditions and separate units/suites in GPUData.sqlite.
SPEC and SPECviewperf are trademarks of the Standard Performance Evaluation
Corporation. Submitted system scores are not universal scores for a GPU model.

Import summary: {len(catalog)} catalog entries; {len(measurements)} measurements;
{len(studies)} separate studies. Exclusions: {dict(excluded)}.

{estimate_validation}

Source content hashes:
{json.dumps(provenance,indent=2)}

Upstream catalog license follows:
{license_text}
'''
    (OUTPUT/'GPUDataNotice.txt').write_text(notice.rstrip()+'\n')
    print(f'{len(catalog)} GPUs, {len(measurements)} measurements, {len(studies)} studies')
    print(collections.Counter(g['category'] for g in catalog))
    print(collections.Counter(m['studyID'] for m in measurements))


if __name__ == '__main__':
    main()
