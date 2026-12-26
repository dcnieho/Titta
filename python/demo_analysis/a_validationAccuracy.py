"""Validation results of each recording: accuracy, precision (RMS and STD) and data loss of both eyes.

The result of each eye comes from the last calibration that was validated for that eye. The last column tells which
version of Titta computed them. Do not compare results of version 2 with those of version 3, as the formulas differ.
"""
import pandas as pd

from load_recording import analysis_folder, find_recordings, load_recording
from titta.analysis import recording_metrics

folder = analysis_folder()
(folder / 'results').mkdir(exist_ok=True)

NAMES = {'accuracy': 'acc {} (deg)', 'rms': 'rms {} (deg)', 'std': 'std {} (deg)', 'data_loss': 'data loss {} (%)'}

rows = []
for file in find_recordings(folder):
    session = load_recording(file, gaze=False)
    metrics = recording_metrics(session.calibration if 'calibration' in session else [])
    row = {'subject': file.stem}
    for name, label in NAMES.items():
        for eye in ('left', 'right'):
            row[label.format(eye[0].upper())] = metrics[f'{name}_{eye}']
    row['Titta version'] = 2 if 'metrics' in session else 3
    rows.append(row)
if rows:
    result = pd.DataFrame(rows)
    print(result.to_string(index=False))
    result.to_csv(folder / 'results/validation_metrics.tsv', sep='\t', index=False, float_format='%.3f', na_rep='NaN')
