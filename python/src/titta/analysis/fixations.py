"""Fixations in gaze data."""
import numpy as np
import pandas as pd

#: Columns of a table with fixations, and the names that I2MC uses
_I2MC_NAMES = {
    'FixStart': 'startT', 'FixEnd': 'endT', 'FixDur': 'dur', 'XPos': 'xpos', 'YPos': 'ypos', 'RMSxy': 'RMSxy', 'BCEA': 'BCEA',
    'FixRangeX': 'fixRangeX', 'FixRangeY': 'fixRangeY', 'StartSample': 'start', 'EndSample': 'end',
    'FlankDataLoss': 'flankdataloss', 'FracInterpolated': 'fracinterped', 'Cutoff': 'cutoff'}
FIXATION_COLUMNS = tuple(_I2MC_NAMES)


def detect_fixations(trial, distance=65, **options):
    """Classify fixations in a trial with I2MC, which needs ``pip install I2MC``.

    ``distance`` between the eyes and the screen is in cm. Other options are passed on to I2MC,
    such as ``maxMergeDist`` in pixels and ``minFixDur`` in ms. By default they fit the sampling
    frequency. Gaze is not interpolated, and fixations are not joined, across a moment at which
    other eyes were calibrated.

    Returns a table with a row per fixation: start, end and duration in ms from stimulus onset, median
    position in pixels, precision (RMS and BCEA) and range in degrees, numbers of the first and last sample
    of ``trial.samples`` counted from 1, whether there is data loss next to the fixation, the fraction
    of its samples that was interpolated, and the I2MC cutoff of the trial.

    Please cite https://doi.org/10.3758/s13428-016-0822-1 when you use I2MC.
    """
    try:
        import I2MC
    except ImportError as e:
        raise ImportError('Detecting fixations needs I2MC. Install it with: pip install I2MC') from e
    freq = trial.frequency
    par = {'xres': trial.resolution[0], 'yres': trial.resolution[1], 'missingx': np.nan, 'missingy': np.nan, 'freq': freq}
    if trial.screen_size:
        par |= {'scrSz': [mm / 10 for mm in trial.screen_size], 'disttoscreen': distance}
    if freq > 120:
        par |= {'downsamples': [2, 5, 10], 'chebyOrder': 8}
    elif freq == 120:
        par |= {'downsamples': [2, 3, 5], 'chebyOrder': 7}
    else:
        par |= {'downsamples': [2, 3], 'downsampFilter': False}
    par |= options

    samples = trial.samples
    used = samples[['left_used', 'right_used']].to_numpy(bool)
    edges = [0, *np.flatnonzero((used[1:] != used[:-1]).any(axis=1)) + 1, len(used)]
    tables = []
    for first, last in zip(edges, edges[1:]):
        if last - first < max(2, np.ceil(par.get('minFixDur', 40) * freq / 1000)):
            continue
        part = samples.iloc[first:last]
        data = {'time': part.time.to_numpy()}
        for eye, use in zip(('left', 'right'), used[first]):
            if use:
                data |= {f'{eye[0].upper()}_{axis.upper()}': part[f'{eye}_{axis}'].to_numpy() for axis in 'xy'}
        if len(data) == 1 or all(np.isnan(data[k]).all() for k in data if k != 'time'):
            continue
        fix = I2MC.I2MC(data, par, logging=False)[0]
        if not fix or not len(fix['start']):
            continue
        table = pd.DataFrame({name: fix.get(key, np.nan) for name, key in _I2MC_NAMES.items()})
        table[['StartSample', 'EndSample']] += first + 1
        tables.append(table)
    if not tables:
        return pd.DataFrame({name: pd.Series(dtype=float) for name in FIXATION_COLUMNS})
    return pd.concat(tables, ignore_index=True)
