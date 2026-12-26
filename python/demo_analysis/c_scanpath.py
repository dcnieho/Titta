"""Draw a scan path for each trial. Run b_detFix.py first."""
import numpy as np

from load_recording import analysis_folder, load_trials
from titta.analysis import draw_dot, draw_label, draw_line, load_aois, save_image, trial_image

PERIOD = 0, np.inf          # ms from stimulus onset
SIZE_BY_DURATION = True
RADIUS = 18                 # of a fixation of 200 ms, in pixels of the image
OPACITY = .65
FIRST, OTHER, LAST = (0, 200, 70), (40, 130, 255), (240, 60, 40)    # colors
CONNECT = True
NUMBERS = True
SHOW_AOIS = False           # draw the outlines of the areas of interest

folder = analysis_folder()
out = folder / 'results/scanpaths'
out.mkdir(parents=True, exist_ok=True)

for trial in load_trials(folder, gaze=False, fixations=True):
    print(trial.id)
    aoi_folder = folder / 'AOIs' / trial.name
    image, scale = trial_image(trial, folder / 'stimuli', load_aois(aoi_folder) if SHOW_AOIS and aoi_folder.is_dir() else None)
    fix = trial.fixations
    # Only the part of a fixation that is within the period counts
    start = np.maximum(fix.FixStart, max(0, PERIOD[0]))
    end = np.minimum(fix.FixStart + fix.FixDur, min(trial.duration, PERIOD[1]))
    duration = (end - start).to_numpy()
    xy = (fix[['XPos', 'YPos']].to_numpy() - trial.rect[:2]) * scale
    xy, duration = xy[duration > 0], duration[duration > 0]
    if CONNECT:
        for a, b in zip(xy, xy[1:]):
            draw_line(image, a, b, 2, (255, 255, 255), OPACITY)
    for k, position in enumerate(xy):
        radius = RADIUS * np.sqrt(duration[k] / 200) if SIZE_BY_DURATION else RADIUS
        draw_dot(image, position, radius, FIRST if k == 0 else LAST if k == len(xy) - 1 else OTHER, OPACITY)
        if NUMBERS:
            draw_label(image, str(k + 1), position)
    save_image(out / f'{trial.id}.png', image)
