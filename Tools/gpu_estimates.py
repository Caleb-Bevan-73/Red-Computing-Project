# Maintenance tooling only: the Swift app consumes its prepared resources and does not execute this module.
# Maintenance inputs and outputs are separate from the app’s offline resource-reading path.
"""Explicit, reproducible raster heuristics. Never overwrite measured results."""
import math
import statistics


# Append labeled raster estimates only for eligible gaps while retaining the original measurement evidence.
def add_estimates(catalog, measurements, raw):
    # Prepare an ID lookup once before processing individual products, keeping identity separate from list
    # position.
    specs = {g['id']: g for g in raw}
    # Prepare an ID lookup once before processing individual products, keeping identity separate from list
    # position.
    records = {g['id']: g for g in catalog}
    # Bridge Alchemist only through the measured A770/A750-to-B580 game results.
    # Process each resolution separately so scores from different test conditions are not mixed.
    for resolution in ['1080p','1440p','4K']:
        review = {m['gpuID']: m['value'] for m in measurements if m['studyID'] == 'raster-b580' and m['resolution'] == resolution}
        b580 = next(g['id'] for g in catalog if g['name'] == 'Arc B580')
        current_b580 = next(m['value'] for m in measurements if m['gpuID'] == b580 and m['studyID'] == 'raster-current' and m['resolution'] == resolution)
        for gpu in catalog:
            if gpu['architecture'] != 'Xe-HPG' or gpu['id'] not in review:
                continue
            measurements.append(dict(id=f'arc-calibrated:{gpu["id"]}:{resolution}',gpuID=gpu['id'],studyID='raster-current',
                resolution=resolution,configuration='Standard',value=round(review[gpu['id']] / review[b580] * current_b580, 1),
                low=None,sourceURL='https://www.tomshardware.com/pc-components/gpus/intel-arc-b580-review-the-new-usd249-gpu-champion-has-arrived/4',
                estimated=True,context='Estimated · measured Arc game-suite ratio',
                estimateMethod='Measured 17-game GPU/B580 ratio scaled to the current B580 result. Game suites differ; this projection is not a direct current-suite measurement.'))
    # Despite this historical variable name, the snapshot also includes the
    # explicitly labeled Arc projections above; their estimation flags are retained.
    measured = list(measurements)
    # Require positive numeric compute and bandwidth inputs before a record may participate in specification
    # scaling.
    # Freeze the input pool so predictions added below cannot become their own
    # training peers during the same pass.
    def usable(g):
        return all(isinstance(g.get(k), (int, float)) and g[k] > 0 for k in ('fp32', 'memoryBandwidth'))
    # Use the nearest supported peers and bounded specification ratios to estimate a missing value,
    # returning its peer provenance.
    def predict(target, anchors):
        candidates = []
        for source, score in anchors:
            if source['id'] == target['id'] or not usable(source):
                continue
            compute = target['fp32'] / source['fp32']
            bandwidth = target['memoryBandwidth'] / source['memoryBandwidth']
            if not (0.125 <= compute <= 8 and 0.125 <= bandwidth <= 8):
                continue
            distance = abs(math.log(compute)) + abs(math.log(bandwidth))
            # Log distance treats a ratio and its reciprocal equally. The
            # exponents are modeling assumptions, not measured hardware laws.
            scale = compute ** 0.6 * bandwidth ** 0.4
            # A conservative capacity penalty, not a claim that VRAM determines speed.
            if target.get('memorySize') and source.get('memorySize'):
                scale *= min(1, (target['memorySize'] / source['memorySize']) ** 0.25)
            candidates.append((distance, score * scale, source['name']))
        candidates.sort()
        nearest = candidates[:3]
        if not nearest:
            return None
        # The offset keeps an exact specification-ratio match finite. Normalize
        # by the total weight so the result remains a weighted average of peers.
        weights = [1 / (0.2 + c[0]) for c in nearest]
        value = sum(c[1] * w for c, w in zip(nearest, weights)) / sum(weights)
        # Keep a weaker-on-all-inputs estimate below a measured peer. This is a
        # modeling constraint, not a correction to any published measurement.
        ceilings = [score for source, score in anchors if source['id'] != target['id']
                    and usable(source) and target['fp32'] <= source['fp32']
                    and target['memoryBandwidth'] <= source['memoryBandwidth']
                    and target.get('memorySize', 0) <= source.get('memorySize', 0)]
        if ceilings:
            value = min(value, min(ceilings))
        return value, [c[2] for c in nearest]

    errors = []
    for suite in ['raster-2022', 'raster-current']:
        # Process each resolution separately so scores from different test conditions are not mixed.
        for resolution in ['1080p', '1080p Medium', '1440p', '4K']:
            direct = [m for m in measured if m['studyID'] == suite and m['resolution'] == resolution]
            if not direct:
                continue
            direct_ids = {m['gpuID'] for m in direct}
            for gpu in catalog:
                target = specs.get(gpu['id'])
                if gpu.get('aggregate') or not target or not usable(target) or not gpu.get('year') or gpu['year'] < 2014:
                    continue
                same = lambda m: records[m['gpuID']]['vendor'] == gpu['vendor'] and records[m['gpuID']]['architecture'] == gpu['architecture']
                anchors = [(specs[m['gpuID']], m['value']) for m in direct if same(m) and m['gpuID'] in specs]
                basis = 'Same vendor/architecture; '+('Arc peers calibrated using measured 17-game A770/A750-to-B580 ratios. ' if gpu['vendor'] == 'intel' and suite == 'raster-current' else '')
                prediction = predict(target, anchors)
                if not prediction:
                    continue
                value, names = prediction
                if gpu['id'] in direct_ids:
                    # Predict a known GPU without using itself as an anchor;
                    # collect error for validation instead of replacing its score.
                    actual = next(m['value'] for m in direct if m['gpuID'] == gpu['id'])
                    errors.append(abs(value / actual - 1))
                    continue
                measurements.append(dict(id=f'estimate:{suite}:{gpu["id"]}:{resolution}', gpuID=gpu['id'],
                    studyID=suite, value=round(value, 1), resolution=resolution, configuration='Standard',
                    context='Estimated · specification-based raster model', low=None, sourceURL=None,
                    estimated=True, estimateMethod=basis+'Up to 3 nearest peers: '+', '.join(names)+
                    '. Compute ratio^0.6 × bandwidth ratio^0.4; reduced for lower VRAM; capped at measured peers with no weaker compute, bandwidth, or VRAM. Nominal clocks; laptop power and workstation drivers are not modeled.'))
    # Extend the current chart using older game-suite results, explicitly as estimates.
    # Calibrate each vendor/resolution only on exact GPUs measured in both suites.
    existing = {(m['gpuID'], m['studyID'], m['resolution']) for m in measurements}
    older = [m for m in measurements if m['studyID'] == 'raster-2022']
    # Process each resolution separately so scores from different test conditions are not mixed.
    for resolution in ['1080p', '1440p', '4K']:
        for vendor in ['amd', 'nvidia', 'intel']:
            historical = {m['gpuID']: m['value'] for m in measured
                          if m['studyID'] == 'raster-2022' and m['resolution'] == resolution
                          and records[m['gpuID']]['vendor'] == vendor}
            shared = [m['value'] / historical[m['gpuID']] for m in measured
                      if m['studyID'] == 'raster-current' and m['resolution'] == resolution
                      and m['gpuID'] in historical]
            if len(shared) < 3:
                continue
            factor = statistics.median(shared)
            for source in older:
                gpu = records[source['gpuID']]
                identity = (gpu['id'], 'raster-current', resolution)
                if source['resolution'] != resolution or gpu['vendor'] != vendor or identity in existing:
                    continue
                if gpu.get('aggregate') or (gpu.get('year') or 0) < 2014:
                    continue
                measurements.append(dict(id=f'bridge:raster-current:{gpu["id"]}:{resolution}',
                    gpuID=gpu['id'], studyID='raster-current', value=round(source['value'] * factor, 1),
                    resolution=resolution, configuration='Standard', context='Estimated · historical game-suite projection',
                    low=None, sourceURL='https://www.tomshardware.com/reviews/gpu-hierarchy,4388-2.html', estimated=True,
                    estimateMethod=f'Historical raster result {source["value"]} × {factor:.3f}; median ratio of {len(shared)} exact {vendor.upper()} GPUs measured in both suites at {resolution}. Assumes this vendor-wide relationship extends to older architectures; game compatibility and driver differences may invalidate it. '+(source.get('estimateMethod') or 'Historical input is measured.')))
                # Later filling stages must see this slot as occupied too, so
                # they cannot append a second projection for the same conditions.
                existing.add(identity)
    # Older source tables sometimes publish only 1080p. Project missing higher
    # resolutions using a disclosed vendor-wide measured resolution ratio.
    base_rows = [m for m in measurements if m['studyID'] == 'raster-current' and m['resolution'] == '1080p']
    existing = {(m['gpuID'], m['studyID'], m['resolution']) for m in measurements}
    for vendor in ['amd', 'nvidia', 'intel']:
        baseline = {m['gpuID']: m['value'] for m in measured if m['studyID'] == 'raster-current'
                    and m['resolution'] == '1080p' and records[m['gpuID']]['vendor'] == vendor}
        # Process each resolution separately so scores from different test conditions are not mixed.
        for resolution in ['1440p', '4K']:
            ratios = [m['value'] / baseline[m['gpuID']] for m in measured if m['studyID'] == 'raster-current'
                      and m['resolution'] == resolution and m['gpuID'] in baseline]
            if len(ratios) < 3:
                continue
            factor = statistics.median(ratios)
            for source in base_rows:
                gpu = records[source['gpuID']]
                identity = (gpu['id'], 'raster-current', resolution)
                if gpu['vendor'] != vendor or (gpu.get('year') or 0) < 2014 or identity in existing:
                    continue
                measurements.append(dict(source, id=f'resolution:raster-current:{gpu["id"]}:{resolution}',
                    resolution=resolution, value=round(source['value'] * factor, 1), estimated=True, low=None,
                    context='Estimated · historical and resolution projection',
                    estimateMethod=f'1080p input × {factor:.3f}, median resolution ratio from {len(ratios)} measured {vendor.upper()} GPUs. Assumes older hardware scales similarly; VRAM limitations may make this optimistic. '+(source.get('estimateMethod') or 'Measured 1080p input.')))
                existing.add(identity)
    return f'Raster model leave-one-out median absolute percentage error: {statistics.median(errors):.1%} across {len(errors)} measured rows. This checks desktop peers, not mobile/workstation accuracy.' if errors else 'No validation peers available.'
