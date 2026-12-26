"""Find out in which areas of interest the fixations are. Run b_detFix.py first.

If areas overlap, a fixation in several of them has a row for each. Then count each fixation once when you add up
durations. AOINr is 0 for fixations on the stimulus outside all areas, -1 beside the stimulus and -2 outside the screen.
"""
import pandas as pd

from load_recording import analysis_folder, load_trials
from titta.analysis import find_aois, load_aois

THRESHOLD = .8      # brighter pixels are inside an area, from 0 (black) to 1 (white). Use the same value in d_drawAOIs.py

folder = analysis_folder()

tables, aois = [], {}
for trial in load_trials(folder, gaze=False, fixations=True):
    if trial.name not in aois:
        aoi_folder = folder / 'AOIs' / trial.name
        aois[trial.name] = load_aois(aoi_folder, THRESHOLD) if aoi_folder.is_dir() else {}
        if not aois[trial.name]:
            print(f'There are no areas of interest for {trial.name}')
    fix = trial.fixations.reset_index(drop=True)
    fix.insert(2, 'FixNr', range(1, len(fix) + 1))
    fix = fix[fix.FixStart >= 0]        # those that started before the stimulus are left out
    hits = find_aois(fix.XPos, fix.YPos, trial.resolution, trial.rect, aois[trial.name])
    table = fix.iloc[hits['index']].reset_index(drop=True)
    tables.append(table[['Subject', 'RunNr', 'Stimulus', 'FixNr', 'FixStart', 'FixDur', 'XPos', 'YPos', 'RMSxy', 'BCEA',
                         'FracInterpolated']].join(hits[['AOINr', 'AOIName']]))
if tables:
    result = pd.concat(tables)
    result.to_csv(folder / 'results/AOIfixations.tsv', sep='\t', index=False)
    print(result.groupby(['Stimulus', 'AOIName']).FixDur.agg(fixations='count', total_ms='sum').to_string())
