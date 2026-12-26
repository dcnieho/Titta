"""Draw the gaze during each validation, with accuracy, precision and data loss.

Recordings of version 2 cannot be drawn, as they do not contain the gaze during the validation.
"""
from matplotlib import pyplot as plt

from load_recording import analysis_folder, find_recordings, load_recording
from titta.analysis import plot_validation, saved_validations

SELECTED_ONLY = True        # only the last validation of the calibration that was used, or all of them

folder = analysis_folder()
out = folder / 'results/validation'
out.mkdir(parents=True, exist_ok=True)

for file in find_recordings(folder):
    session = load_recording(file, gaze=False)
    for k, calibration in enumerate(session.calibration if 'calibration' in session else [], 1):
        for attempt, number, eye, validation in saved_validations(calibration, SELECTED_ONLY):
            name = f'{file.stem}_session{k:02d}_attempt{attempt:02d}_validation{number:02d}'
            print(name)
            axes = plot_validation(validation, eye, name)
            axes.figure.savefig(out / f'{name}.png', dpi=120)
            plt.close(axes.figure)
