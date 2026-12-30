"""Make a heatmap of the gaze on each stimulus."""
import numpy as np

from load_recording import analysis_folder, load_trials
from titta.analysis import Heatmap, overlay, resize_image, save_image, trial_image

SOURCE = 'fixations'        # 'fixations', which needs b_detFix.py, or 'samples'
PERIOD = 0, np.inf          # ms from stimulus onset
PER_PARTICIPANT = False     # one heatmap per participant, or one for all of them
WEIGHT_DURATION = True      # longer fixations count more
NORMALIZE = True            # each participant counts equally. Otherwise, the map shows the mean time in ms
DISTANCE = 65               # cm between the eyes and the screen
SIGMA = 1                   # standard deviation of the Gaussian for each fixation, in degrees
OPACITY = .75
THRESHOLD = .05             # below this fraction of the highest value, the image is not colored
SCALE = 1                   # for example .5 makes a smaller image
GRID_STEP = 0               # 0 is exact. For example 4 is less exact, but faster with many samples
SAVE_VALUES = False         # also save the values, as a NumPy file

folder = analysis_folder()
out = folder / 'results/heatmaps'
out.mkdir(parents=True, exist_ok=True)

groups = {}
for trial in load_trials(folder, gaze=SOURCE == 'samples', fixations=SOURCE == 'fixations'):
    groups.setdefault(f'{trial.subject}_{trial.name}' if PER_PARTICIPANT else trial.name, []).append(trial)
for name, trials in groups.items():
    image, _ = trial_image(trials[0], folder / 'stimuli')
    image = resize_image(image, [round(n * SCALE) for n in image.shape[1::-1]])
    heatmap = Heatmap(trials, image.shape[1::-1], SOURCE, DISTANCE, SIGMA, GRID_STEP)
    values, count = heatmap.map(*PERIOD, WEIGHT_DURATION, NORMALIZE)
    print(f'{name}: {count} participants')
    save_image(out / f'{name}_n{count}.png', overlay(image, values, opacity=OPACITY, threshold=THRESHOLD))
    if SAVE_VALUES:
        np.save(out / f'{name}_n{count}.npy', values)
