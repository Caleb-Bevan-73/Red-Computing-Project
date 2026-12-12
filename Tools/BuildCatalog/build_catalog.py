#!/usr/bin/env python3
# Maintenance tooling only: the Swift app consumes its prepared resources and does not execute this module.
# Maintenance inputs and outputs are separate from the app’s offline resource-reading path.
"""Generate offline build parts from the unchanged comparison snapshots.

The original GPU source must match the hash already recorded in GPUDataNotice.
No app networking, price inference, benchmark-to-power conversion or fuzzy ID matching.
"""
import argparse
import hashlib
import json
import re
import sqlite3
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
GPU_HASH = 'be4f2313caac53404c2f13648e75bddc9e07a062eb2f462554ccd97922f7d4ba'
LEGACY = {
    'amd-ryzen-5-7600-desktop-raphael-7000-series-zen-4-rdna2-based': '7600',
    'intel-core-i5-14600k-desktop-raptor-lake-s-refresh': '14600k',
    'amd-radeon-rx-7800-xt': '7800xt',
    'nvidia-geforce-rtx-4070-super': '4070s',
}
# These three explicit VRAM variants were added by the original comparison importer.
# Retain their own IDs and memory facts, borrowing only the documented family bus.
GPU_BUS_ALIASES = {
    'amd-radeon-rx-550-4gb-640sp': 'amd-radeon-rx-550-640sp',
    'amd-radeon-rx-5500-xt-8gb': 'amd-radeon-rx-5500-xt',
    'intel-arc-a770-8gb': 'intel-arc-a770',
}


# Read the bundled CPU or GPU snapshot through an explicit read-only SQLite connection.
def read_database(kind):
    path = ROOT / 'Red Computing/Models' / f'{kind}Data.sqlite'
    with sqlite3.connect(f'file:{path}?mode=ro', uri=True) as db:
        db.row_factory = sqlite3.Row
        return [dict(r) for r in db.execute(f'SELECT * FROM {kind.lower()} ORDER BY vendor, name, id')]


# Return the reason a CPU is excluded from installable build parts; None means this exclusion rule permits
# it.
def cpu_exclusion(r):
    if r['category'] not in ('desktop', 'workstation'):
        return 'Laptop processor; not a desktop build component.'
    if 'BGA' in (r['socket'] or '').upper() or r['family'] == 'Tiger Lake-B' or re.fullmatch(r'Core i[357]-\d+R', r['name']):
        return 'Soldered BGA desktop processor, not a socketed replacement.'
    return None


# Normalize a documented socket and apply only the explicitly listed platform supplements before deriving
# memory choices.
def cpu_platform(r):
    # The source sometimes omits row-spanned sockets. Limit supplements to the
    # manufacturer-documented modern platforms; do not guess older missing facts.
    socket = re.sub(r'\s+', '', r['socket']) if r['socket'] else None
    family = r['family']
    if not socket:
        if any(t in family for t in ('Raphael (7000', 'Granite Ridge (9000', 'Phoenix (8000', 'Gorgon Point AM5')):
            socket = 'AM5'
        elif any(t in family for t in ('Summit Ridge', 'Pinnacle Ridge', 'Matisse', 'Vermeer', 'Cezanne', 'Renoir', 'Picasso', 'Raven Ridge')):
            socket = 'AM4'
        elif any(t in family for t in ('Alder Lake-S', 'Raptor Lake-S')):
            socket = 'LGA1700'
        elif 'Arrow Lake-S' in family:
            socket = 'LGA1851'
    memory = {'AM5': ['DDR5'], 'AM4': ['DDR4'], 'LGA1700': ['DDR4', 'DDR5'], 'LGA1851': ['DDR5']}.get(socket)
    return socket, memory


# Reject mobile, aggregate, integrated, or unsupported installation records; unreviewed interfaces stop
# generation.
def gpu_exclusion(r, raw):
    if r['mobile'] or r['category'] == 'laptop':
        return 'Laptop/mobile hardware; not a desktop add-in card.'
    if r['aggregate']:
        return 'Grouped benchmark family; not an individual hardware variant.'
    if raw is None:
        raise ValueError(f"Unreviewed GPU source identity: {r['id']}")
    if 'MXM' in raw.get('busInterface', ''):
        return 'MXM module; requires a different mobile/embedded assembly.'
    if raw.get('slot') == 'IGP' or raw.get('busInterface') in ('IGP', 'Ring Bus'):
        return 'System-integrated/soldered graphics; source does not identify a separate desktop add-in card.'
    if raw.get('busInterface') not in ('PCI', 'Apple MPX', 'AGP 8x') and not re.fullmatch(r'PCIe \d+\.\d+ x\d+', raw.get('busInterface', '')):
        raise ValueError(f"Unreviewed GPU installation interface: {r['id']}")
    return None


# Construct the common product dictionary while keeping category-specific specification fields explicit.
def product(id, name, kind, detail, technology, resource, **specs):
    return dict(id=id, name=name, kind=kind, detail=detail, technology=technology, resource=resource, **specs)


# Assemble the explicitly maintained motherboard, memory, storage, and PSU records alongside their source
# evidence.
def curated_products():
    result = []
    boards = [
        ('tuf-b650m-plus-wifi', 'TUF GAMING B650M-PLUS WIFI', 'tuf-gaming', 'AM5', 'B650', 'DDR5', 256, 5200),
        ('prime-b650-plus', 'PRIME B650-PLUS', 'prime', 'AM5', 'B650', 'DDR5', 192, 5200),
        ('tuf-b550-plus-wifi-ii', 'TUF GAMING B550-PLUS WIFI II', 'tuf-gaming', 'AM4', 'B550', 'DDR4', 128, 3200),
        ('tuf-b760-plus-wifi', 'TUF GAMING B760-PLUS WIFI', 'tuf-gaming', 'LGA1700', 'B760', 'DDR5', 192, 5600),
        ('tuf-z890-plus-wifi', 'TUF GAMING Z890-PLUS WIFI', 'tuf-gaming', 'LGA1851', 'Z890', 'DDR5', 256, None),
    ]
    for id, name, series, socket, chipset, generation, capacity, speed in boards:
        slug = name.lower().replace(' ', '-')
        url = f'https://www.asus.com/motherboards-components/motherboards/{series}/{slug}/'
        result.append(product(id, 'ASUS ' + name, 'Motherboard', f'ASUS · {chipset} · {socket} · {generation}',
            'Verify the exact CPU support list, installed BIOS, DIMM qualification and manual. CPU-dependent PCIe lane widths, power cabling and cooling are not assumed.', url + 'techspec/',
            motherboard=dict(socket=socket, chipset=chipset, supportedCPUs={}, cpuSupportURL=url + 'helpdesk_cpu/',
                memoryGeneration=generation, memorySlots=4, maximumMemoryGB=capacity, memorySpeed=speed,
                memoryProfile='EXPO' if socket == 'AM5' else 'XMP', gpuInterface='PCIe', gpuSlotGeneration=None, gpuSlotLanes=None,
                storageInterface='PCIe NVMe', storageFormFactors=['M.2 2280'], recommendedStorageSlot='the manual-designated M.2 NVMe slot',
                installationNote='Confirm CPU-dependent slot wiring, heatsink fit and shared connections in the exact manual.',
                epsConnectors=None, powerConnectionNote='Verify the exact ATX/EPS connections and supplied cables.')))
    kits = [
        ('KF432C16BBK2/16', 'DDR4', 16, 3200, 'XMP'), ('KF432C16BBK2/32', 'DDR4', 32, 3200, 'XMP'),
        ('KF552C40BBK2-32', 'DDR5', 32, 5200, 'XMP'), ('KF556C40BBK2-32', 'DDR5', 32, 5600, 'XMP'),
        ('KF556C40BBK2-64', 'DDR5', 64, 5600, 'XMP'), ('KF560C30BBEK2-32', 'DDR5', 32, 6000, 'EXPO / XMP'),
        ('KF560C30BBEK2-64', 'DDR5', 64, 6000, 'EXPO / XMP'),
    ]
    for id, generation, capacity, speed, profile in kits:
        result.append(product(id.replace('/', '-'), f'Kingston FURY Beast {capacity} GB {generation}-{speed} kit', 'RAM',
            f'2 × {capacity // 2} GB · {id}',
            'Rated profile speed, not a guaranteed default. Verify CPU/board limits, exact-kit QVL and DIMM placement. Start with automatic memory defaults.',
            'https://www.kingston.com/datasheets/' + id.replace('/', '_') + '.pdf',
            ram=dict(generation=generation, modules=2, capacityGB=capacity, speed=speed, profile=profile)))
    drives = [
        ('MZ-V9P4T0BW', '990 PRO', 4000, 'https://download.semiconductor.samsung.com/resources/data-sheet/samsung_nvme_ssd_990_pro_datasheet_rev.2.0.pdf'),
        *[(f'MZ-V9S{n}T0BW', '990 EVO Plus', n * 1000, 'https://download.semiconductor.samsung.com/resources/data-sheet/samsung_nvme_ssd_990_evo_plus_datasheet_rev.1.0_10139908980019.pdf') for n in (1, 2, 4)],
        *[(f'MZ-V8P{n}T0BW', '980 PRO', n * 1000, 'https://download.semiconductor.samsung.com/resources/data-sheet/Samsung-NVMe-SSD-980-PRO-Data-Sheet_Rev.2.1_10129504060695.pdf') for n in (1, 2)],
    ]
    for id, name, capacity, url in drives:
        result.append(product(id, f'Samsung {name} {capacity // 1000} TB', 'Storage', f'PCIe NVMe · M.2 2280 · {id}',
            'Bare drive, without factory heatsink. One drive per build. Check slot availability, motherboard heatsink and current firmware; advertised capacity differs from formatted capacity.', url,
            storage=dict(interface='PCIe NVMe', formFactor='M.2 2280', capacityGB=capacity)))
    for id, watts, amps, eps in [('CP-9020302', 650, 54.2, 2), ('CP-9020297', 1000, 83.3, 2)]:
        result.append(product(id, f'Corsair RM{watts}e (2025)', 'PSU', f'{watts} W · ATX 3.1 · {id}',
            'Use only the matching supplied cables. Native 600 W 16-pin and the dual 6+2 adapter are alternative paths. The 650 W model has two EPS connectors on one pigtail cable, not two independent cables. Case and cable clearance remain unchecked.',
            'https://www.corsair.com/us/en/explorer/diy-builder/power-supply-units/corsair-rme-series-2025/',
            psu=dict(watts=watts, twelveVoltAmps=amps, atx24PinConnectors=1, epsConnectors=eps, eightPinGPUConnectors=2, native16PinWatts=600,
                independentEPSCables=1 if watts == 650 else 2)))
    return result


# Join eligible snapshot records with curated parts, preserving legacy IDs and recording
# provenance/exclusions.
def build(gpu_source):
    raw_bytes = gpu_source.read_bytes()
    if hashlib.sha256(raw_bytes).hexdigest() != GPU_HASH:
        raise ValueError('GPU input differs from reviewed comparison source')
    raw = {r['id']: r for r in json.loads(raw_bytes)}
    products, excluded_cpu, excluded_gpu = [], {}, {}
    for r in read_database('CPU'):
        reason = cpu_exclusion(r)
        if reason:
            excluded_cpu[r['id']] = reason
            continue
        if r['id'] in LEGACY:
            continue
        socket, memory = cpu_platform(r)
        facts = [r['vendor'].upper(), r['category'].title(), str(r['year']), r['family']]
        if socket:
            facts.append(socket)
        products.append(product('cpu-' + r['id'], r['name'], 'CPU', ' · '.join(facts),
            'Comparison-catalog desktop processor. Socket compatibility alone is not CPU/BIOS support. Missing memory limits, power guidance and installation facts remain unverified; benchmark scores are not compatibility evidence.',
            r['sourceURL'], comparisonID=r['id'], quickChoice=r['name'] in {'Ryzen 5 5600', 'Ryzen 7 7800X3D', 'Ryzen 7 9800X3D', 'Core Ultra 7 265K'}, cpu=dict(socket=socket, memoryGenerations=memory,
                maximumMemoryGB=None, twoModuleSpeeds=None, powerBudgetWatts=None, powerBudgetNote='Planning power has not been documented for this exact processor.')))
    for r in read_database('GPU'):
        source = raw.get(GPU_BUS_ALIASES.get(r['id'], r['id']))
        reason = gpu_exclusion(r, source)
        if reason:
            excluded_gpu[r['id']] = reason
            continue
        if r['id'] in LEGACY:
            continue
        bus = source['busInterface']
        match = re.fullmatch(r'PCIe (\d+)\.\d+ x(\d+)', bus)
        interface = 'PCIe' if match else ('AGP' if bus.startswith('AGP') else bus)
        detail = [r['vendor'].upper(), r['architecture'], r['category'].title(), bus]
        if r['memoryGB'] is not None:
            detail.append(f"{r['memoryGB']:g} GB {r['memoryType'] or ''}".strip())
        products.append(product('gpu-' + r['id'], r['name'], 'GPU', ' · '.join(detail),
            'Desktop catalog variant, not an exact partner-board SKU. Confirm dimensions, power connectors, manufacturer PSU guidance, firmware/driver support and chassis/platform. Historical PCI, AGP and Apple MPX parts need matching slots. Unspecified facts remain unknown.',
            r['sourceURL'], comparisonID=r['id'], quickChoice=r['name'] in {'GeForce RTX 4090', 'GeForce RTX 5070', 'Radeon RX 9070 XT', 'Arc B580'}, gpu=dict(boardPowerWatts=int(r['powerW']) if r['powerW'] and float(r['powerW']).is_integer() else None,
                interface=interface, recommendedPSUWatts=None, minimum12VAmps=None,
                pcieGeneration=int(match[1]) if match else None, pcieLanes=int(match[2]) if match else None,
                eightPinConnectors=None, supports16PinCable=None, required16PinWatts=None)))
    products += curated_products()
    if len({r['id'] for r in products}) != len(products):
        raise ValueError('Duplicate build product identity')
    # Track exact source bytes with a digest; a familiar filename alone does not establish provenance.
    snapshot = dict(version=1, legacyLinks={v: k for k, v in LEGACY.items()}, products=products,
        excludedCPU=excluded_cpu, excludedGPU=excluded_gpu,
        sourceHashes={name: hashlib.sha256((ROOT / 'Red Computing/Models' / name).read_bytes()).hexdigest()
            for name in ('CPUData.sqlite', 'GPUData.sqlite')})
    return snapshot


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--gpu-source', type=Path, required=True)
    parser.add_argument('--output', type=Path, default=ROOT / 'Red Computing/Models/BuildCatalogSupplement.json')
    parser.add_argument('--check', action='store_true', help='Compare regenerated bytes without changing the resource')
    args = parser.parse_args()
    snapshot = build(args.gpu_source)
    encoded = json.dumps(snapshot, ensure_ascii=False, indent=2) + '\n'
    if args.check:
        if args.output.read_text() != encoded:
            raise SystemExit('Build catalog is stale; regenerate and review the changed data.')
    else:
        args.output.write_text(encoded)
    print(json.dumps({'products': len(snapshot['products']), 'byKind': {k: sum(r['kind'] == k for r in snapshot['products']) for k in ('CPU', 'GPU', 'Motherboard', 'RAM', 'Storage', 'PSU')}, 'excludedCPU': len(snapshot['excludedCPU']), 'excludedGPU': len(snapshot['excludedGPU'])}))
