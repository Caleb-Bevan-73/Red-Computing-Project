# Maintenance tooling only: the Swift app consumes its prepared resources and does not execute this module.
# Maintenance inputs and outputs are separate from the app’s offline resource-reading path.
"""A relative average, not a fictitious common FPS benchmark."""
import statistics


# Normalize each contributing suite to its own reference GPU before calculating a separate relative average
# Index.
def add_raster_average(catalog, studies, measurements):
    # Normalize each suite against its own RTX 4060 result before combining
    # scores: raw FPS from different game mixes would not share a fair baseline.
    source_ids = ['raster-2022', 'raster-current', 'raster-b580']
    reference = next(g['id'] for g in catalog if g['name'] == 'GeForce RTX 4060')
    studies.append(dict(id='raster-average', mode='raster', title='Average raster performance', unit='Index',
        sourceURL='https://www.tomshardware.com/reviews/gpu-hierarchy,4388.html',
        notes='Each contributing game-suite geometric mean is divided by that suite’s RTX 4060 result at the same resolution (RTX 4060 = 100). The arithmetic mean of available normalized suite scores is shown. Measured inputs take precedence; estimates are used only for GPUs with no measured input. Different GPUs may have different suite coverage, so this is an approximate comparison, not measured FPS. Suites receive equal weight; shared games are not independent samples.',
        resolutions=['1080p','1440p','4K'], configurations=['Standard'], published='Compiled 2026-12-06'))
    # Derived averages read a fixed input snapshot, never rows this pass appends.
    # Study IDs also keep this relative index separate from its contributing suites.
    # Freeze the input pool so results appended later in this pass do not recursively become new source
    # evidence.
    original = list(measurements)
    # Process each resolution separately so scores from different test conditions are not mixed.
    for resolution in ['1080p','1440p','4K']:
        baselines = {m['studyID']: m['value'] for m in original if m['gpuID'] == reference
                     and m['studyID'] in source_ids and m['resolution'] == resolution and not m.get('estimated')}
        for gpu in catalog:
            rows = [m for m in original if m['gpuID'] == gpu['id'] and m['studyID'] in baselines
                    and m['resolution'] == resolution]
            direct = [m for m in rows if not m.get('estimated')]
            # A measured input takes precedence over all estimates for this GPU.
            inputs = direct or rows
            if not inputs:
                continue
            value = statistics.mean(m['value'] / baselines[m['studyID']] * 100 for m in inputs)
            sources = ', '.join(m['studyID'] for m in inputs)
            measurements.append(dict(id=f'average:{gpu["id"]}:{resolution}', gpuID=gpu['id'],
                studyID='raster-average', resolution=resolution, configuration='Standard', value=round(value, 2),
                low=None, sourceURL=None, estimated=not bool(direct),
                context=f'{len(inputs)} suite'+('s' if len(inputs) != 1 else '')+' · RTX 4060 = 100 · '+('estimated inputs' if not direct else 'measured inputs'),
                estimateMethod='Arithmetic mean of normalized results from '+sources+'. '+
                    (' '.join(m.get('estimateMethod') or '' for m in inputs) if not direct else 'Measured input averages; test suites are not identical.')))
