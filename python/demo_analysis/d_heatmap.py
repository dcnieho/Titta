"""Make a heatmap of the fixations on each stimulus. Run b_detFix.py first."""
import numpy as np

from load_recording import analysis_folder, load_trials
from titta.analysis import Heatmap, overlay, save_image, trial_image

PERIOD = 0, np.inf          # ms from stimulus onset
PER_PARTICIPANT = False     # one heatmap per participant, or one for all of them
WEIGHT_DURATION = True      # longer fixations count more
NORMALIZE = True            # each participant counts equally
DISTANCE = 65               # cm between the eyes and the screen
SIGMA = 1                   # standard deviation of the Gaussian for each fixation, in degrees
OPACITY = .75
THRESHOLD = .05             # below this fraction of the highest value, the image is not colored
SAVE_VALUES = False         # also save the values, as a NumPy file

folder = analysis_folder()
out = folder / 'results/heatmaps'
out.mkdir(parents=True, exist_ok=True)

groups = {}
for trial in load_trials(folder, gaze=False, fixations=True):
    groups.setdefault(f'{trial.subject}_{trial.name}' if PER_PARTICIPANT else trial.name, []).append(trial)
for name, trials in groups.items():
    image, _ = trial_image(trials[0], folder / 'stimuli')
    values, count = Heatmap(trials, image.shape[1::-1], 'fixations', DISTANCE, SIGMA).map(*PERIOD, WEIGHT_DURATION, NORMALIZE)
    print(f'{name}: {count} participants')
    save_image(out / f'{name}_n{count}.png', overlay(image, values, opacity=OPACITY, threshold=THRESHOLD))
    if SAVE_VALUES:
        np.save(out / f'{name}_n{count}.npy', values)
