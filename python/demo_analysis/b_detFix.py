"""Classify fixations with I2MC, and save them to results/allfixations.txt.

The other scripts read this file. To use another algorithm, write a file with the same columns. Times are in ms from
stimulus onset, and positions in pixels on the screen. RMSxy, BCEA and the range are in degrees. A trial without
fixations has one row, with only Subject, RunNr and Stimulus. The other scripts need rows for all trials.

Install I2MC first, with: pip install I2MC. Please cite https://doi.org/10.3758/s13428-016-0822-1 when you use it.
"""
from load_recording import analysis_folder, load_trials
from titta.analysis import detect_fixations

DISTANCE = 65           # cm between the eyes and the screen. It matters little for I2MC
OPTIONS = {
    'maxMergeDist': 15,     # pixels: fixations that are closer together than this are joined
    'minFixDur': 60,        # ms: shorter fixations are left out
}

folder = analysis_folder()
(folder / 'results').mkdir(exist_ok=True)

tables = []
for trial in load_trials(folder):
    if trial.frequency == 30:
        print('Be careful with I2MC for data at 30 Hz. In a brief test, it did not work well with these settings.')
    fixations = detect_fixations(trial, DISTANCE, **OPTIONS)
    print(f'{trial.id}: {len(fixations)} fixations')
    if not len(fixations):
        fixations = fixations.reindex([0])      # an empty row, that tells that this trial was done
    fixations.insert(0, 'Subject', trial.subject)
    fixations.insert(1, 'RunNr', trial.run)
    fixations.insert(2, 'Stimulus', trial.name)
    tables.append(fixations)
if tables:
    with open(folder / 'results/allfixations.txt', 'w', newline='', encoding='utf-8') as file:
        for k, table in enumerate(tables):
            table.to_csv(file, sep='\t', index=False, header=k == 0, float_format='%.10g')
