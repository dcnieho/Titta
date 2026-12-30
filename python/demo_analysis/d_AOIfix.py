"""Find out in which areas of interest the fixations are. Run b_detFix.py first.

If areas overlap, a fixation in several of them has a row for each. Then count each fixation once when you add up
durations. The AOI nr is 0 for fixations on the stimulus outside all areas, -1 beside the stimulus and -2 outside the screen.
The columns are those of MATLAB: times are in ms from stimulus onset, and data loss is the percentage that was interpolated.
"""
import pandas as pd

from load_recording import analysis_folder, load_trials
from titta.analysis import find_aois, load_aois
from titta.struct import get

COLUMNS = {'Subject': 'Subject', 'RunNr': 'RunNr', 'Stimulus': 'stimulus name', 'FixNr': 'fixNr', 'FixStart': 'startT (ms)',
           'FixDur': 'duration (ms)', 'XPos': 'X (pix)', 'YPos': 'Y (pix)', 'RMSxy': 'RMS', 'BCEA': 'BCEA',
           'FracInterpolated': 'data loss (%)', 'AOINr': 'AOI nr', 'AOIName': 'AOI name'}

THRESHOLD = .8      # brighter pixels are inside an area, from 0 (black) to 1 (white). Use the same value in d_drawAOIs.py

folder = analysis_folder()

tables, aois = [], {}
for trial in load_trials(folder, gaze=False, fixations=True):
    if trial.name not in aois:
        aoi_folder = folder / 'AOIs' / trial.name
        aois[trial.name] = load_aois(aoi_folder, THRESHOLD) if aoi_folder.is_dir() else {}
        if not aois[trial.name]:
            print(f'There are no areas of interest for {trial.name}')
    size = get(trial.stimulus, 'size') if trial.stimulus is not None else None      # height and width
    if size is not None and any(mask.shape != tuple(size) for mask in aois[trial.name].values()):
        raise ValueError(f'The areas of interest for {trial.name} do not have the size of this image.')
    fix = trial.fixations.reset_index(drop=True)
    fix.insert(2, 'FixNr', range(1, len(fix) + 1))
    fix = fix[fix.FixStart >= 0]        # those that started before the stimulus are left out
    hits = find_aois(fix.XPos, fix.YPos, trial.resolution, trial.rect, aois[trial.name])
    table = fix.iloc[hits['index']].reset_index(drop=True).join(hits[['AOINr', 'AOIName']])
    table['FracInterpolated'] *= 100
    tables.append(table[list(COLUMNS)].rename(columns=COLUMNS))
if tables:
    result = pd.concat(tables)
    result.to_csv(folder / 'results/AOIfixations.tsv', sep='\t', index=False, float_format='%.10g')
    print(result.groupby(['stimulus name', 'AOI name'])['duration (ms)'].agg(fixations='count', total_ms='sum').to_string())
