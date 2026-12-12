# Maintenance tooling only: the Swift app consumes its prepared resources and does not execute this module.
# Maintenance inputs and outputs are separate from the app’s offline resource-reading path.
"""Fill mobile/pro raster gaps without a category-based performance multiplier."""
import math
import statistics


# Fill eligible mobile/workstation average gaps using explicit peer assumptions, not a generic category
# multiplier.
def extend_mobile_workstation(catalog, measurements, raw):
    # Prepare an ID lookup once before processing individual products, keeping identity separate from list
    # position.
    specs = {g['id']: g for g in raw}
    # Prepare an ID lookup once before processing individual products, keeping identity separate from list
    # position.
    records = {g['id']: g for g in catalog}
    # Explicit, narrow adjacent-revision assumptions; never compare shader counts
    # across unrelated architectures (in particular, no Intel A/B generation jump).
    related = {'Maxwell': 'Maxwell 2.0', 'GCN 1.0': 'GCN 2.0'}
    # Freeze the input pool so results appended later in this pass do not recursively become new source
    # evidence.
    original = list(measurements)
    # Use a fixed source snapshot so new mobile/pro estimates do not recursively
    # seed more predictions. Every appended row retains its estimation method.
    # Process each resolution separately so scores from different test conditions are not mixed.
    for resolution in ['1080p', '1440p', '4K']:
        averages = {m['gpuID']: m for m in original if m['studyID'] == 'raster-average' and m['resolution'] == resolution}
        # Volta has a historical measured index but no modern FPS table. Calibrate
        # that historical index using exact NVIDIA GPUs shared with this average.
        legacy = [m for m in original if m['studyID'] == 'raster-2020']
        ratios = [averages[m['gpuID']]['value'] / m['value'] for m in legacy
                  if m['gpuID'] in averages and not averages[m['gpuID']].get('estimated')
                  and records[m['gpuID']]['vendor'] == 'nvidia']
        if len(ratios) >= 3:
            for m in legacy:
                if records[m['gpuID']]['architecture'] == 'Volta':
                    averages[m['gpuID']] = dict(m, value=m['value'] * statistics.median(ratios),
                        estimated=True, estimateMethod='Historical Volta relative score scaled using shared NVIDIA GPUs; resolution-specific projection is uncertain.')
        for gpu in catalog:
            if gpu['category'] not in ('laptop', 'workstation') or gpu.get('aggregate') or (gpu.get('year') or 0) < 2014:
                continue
            if gpu['id'] in averages:
                continue
            target = specs.get(gpu['id'], {})
            if not all(isinstance(target.get(k), (float, int)) and target[k] > 0 for k in ['fp32', 'memoryBandwidth']):
                continue
            architecture = gpu['architecture']
            has_peers = any(records[i]['architecture'] == architecture for i in averages)
            # Prefer the exact architecture when present; only the explicit map
            # above permits an adjacent-revision fallback. No generic generation jump.
            peer_architecture = architecture if has_peers else related.get(architecture)
            if not peer_architecture:
                continue
            candidates = []
            for identity, measurement in averages.items():
                peer = records[identity]
                source = specs.get(identity, {})
                if peer['vendor'] != gpu['vendor'] or peer['architecture'] != peer_architecture or peer.get('aggregate'):
                    continue
                if not all(isinstance(source.get(k), (float, int)) and source[k] > 0 for k in ['fp32', 'memoryBandwidth']):
                    continue
                compute = target['fp32'] / source['fp32']
                bandwidth = target['memoryBandwidth'] / source['memoryBandwidth']
                if not (1/32 <= compute <= 4 and 1/32 <= bandwidth <= 4):
                    continue
                scale = compute ** 0.6 * bandwidth ** 0.4
                if target.get('memorySize') and source.get('memorySize'):
                    scale *= min(1, (target['memorySize'] / source['memorySize']) ** 0.25)
                distance = abs(math.log(compute)) + abs(math.log(bandwidth))
                candidates.append((distance, measurement['value'] * scale, peer['name'], measurement.get('estimateMethod') or 'Measured inputs'))
            candidates.sort()
            peers = candidates[:3]
            if not peers:
                continue
            weights = [1 / (0.2 + p[0]) for p in peers]
            # Nearby specification ratios receive more weight; the offset keeps
            # an exact ratio match from producing a division by zero.
            value = sum(p[1] * w for p, w in zip(peers, weights)) / sum(weights)
            method = ('Same architecture. ' if architecture == peer_architecture else f'Adjacent revision assumption: {architecture} uses {peer_architecture} efficiency. ')
            method += 'Nominal FP32 ratio^0.6 × memory bandwidth ratio^0.4, reduced for lower VRAM; nearest peers: '+', '.join(p[2] for p in peers)+'. '
            method += 'No laptop/workstation multiplier. Clock and bandwidth differences affect the estimate; configured TGP, cooling, driver and application differences are not measured. Low-confidence estimate, not a professional-workload prediction. Peer provenance: '+ ' | '.join(p[3] for p in peers)
            measurements.append(dict(id=f'mobile-pro:{gpu["id"]}:{resolution}', gpuID=gpu['id'], studyID='raster-average',
                resolution=resolution, configuration='Standard', value=round(max(0.01, value), 2), low=None,
                sourceURL=gpu['sourceURL'], estimated=True, context='Estimated · mobile/workstation raster · nominal configuration', estimateMethod=method))
