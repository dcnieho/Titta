"""Data quality of each trial and eye: how many samples were received, and how many of them are valid.

The expected number of samples follows from the duration of the stimulus. Samples that are missing at the start or end
of a trial, or trials without any samples, therefore also count.
"""
import pandas as pd

from load_recording import analysis_folder, load_trials

folder = analysis_folder()
(folder / 'results').mkdir(exist_ok=True)

tables = []
for trial in load_trials(folder):
    table = trial.quality()
    table.insert(0, 'Subject', trial.subject)
    table.insert(1, 'RunNr', trial.run)
    table.insert(2, 'Stimulus', trial.name)
    tables.append(table)
if tables:
    result = pd.concat(tables)
    print(result.to_string(index=False))
    result.to_csv(folder / 'results/trialDataQuality.tsv', sep='\t', index=False)
