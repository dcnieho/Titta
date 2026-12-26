"""Make a video with a heatmap of the gaze of all participants for each stimulus."""
from load_recording import analysis_folder, load_trials
from titta.analysis import Heatmap, resize_image, trial_image, write_video

SOURCE = 'samples'          # 'samples', or 'fixations', which needs b_detFix.py
WINDOW = 100                # ms: each frame shows the gaze during the last 100 ms. None: all gaze so far
PER_PARTICIPANT = False     # one video per participant, or one for all of them
DISTANCE = 65               # cm between the eyes and the screen
SIGMA = 1                   # standard deviation of the Gaussian for each sample or fixation, in degrees
OPACITY = .75
THRESHOLD = .05             # below this fraction of the highest value, the image is not colored
FPS = 30
SCALE = 1                   # for example .5 makes a smaller video, in less time
GRID_STEP = 0               # 0 is exact. For example 4 is less exact, but faster with many participants
TIMECODE = True

folder = analysis_folder()
out = folder / 'results/heatmapVideos'
out.mkdir(parents=True, exist_ok=True)

groups = {}
for trial in load_trials(folder, gaze=SOURCE == 'samples', fixations=SOURCE == 'fixations'):
    groups.setdefault(f'{trial.subject}_{trial.name}' if PER_PARTICIPANT else trial.name, []).append(trial)
for name, trials in groups.items():
    print(name)
    image, _ = trial_image(trials[0], folder / 'stimuli')
    image = resize_image(image, [round(n * SCALE) for n in image.shape[1::-1]])
    heatmap = Heatmap(trials, image.shape[1::-1], SOURCE, DISTANCE, SIGMA, GRID_STEP)
    write_video(out / f'{name}.mp4', FPS,
                heatmap.video(image, fps=FPS, window=WINDOW, timecode=TIMECODE, opacity=OPACITY, threshold=THRESHOLD))
