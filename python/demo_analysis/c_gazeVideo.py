"""Make a video of the gaze on the stimulus for each trial, with the fixations. Run b_detFix.py first."""
from load_recording import analysis_folder, load_trials
from titta.analysis import gaze_video, load_aois, trial_image, write_video

SHOW_FIXATIONS = True       # False does not need b_detFix.py
SHOW_AOIS = False           # draw the outlines of the areas of interest
FPS = 60                    # but not more than the sampling frequency
OPTIONS = {
    'speed': 1,             # below 1 is slow motion
    'separate_eyes': True,  # red for the left and blue for the right eye, or else their average
    'trail': 0,             # how long the path of the gaze stays visible, in ms
    'grow_fixations': True,
    'include_baseline': False,
    'timecode': True,
}

folder = analysis_folder()
out = folder / 'results/gazeVideos'
out.mkdir(parents=True, exist_ok=True)

for trial in load_trials(folder, fixations=SHOW_FIXATIONS):
    print(trial.id)
    aoi_folder = folder / 'AOIs' / trial.name
    image, scale = trial_image(trial, folder / 'stimuli', load_aois(aoi_folder) if SHOW_AOIS and aoi_folder.is_dir() else None)
    fps = min(FPS, trial.frequency)
    write_video(out / f'{trial.id}.mp4', fps, gaze_video(trial, image, scale, fps, **OPTIONS))
