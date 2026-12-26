"""Show the gaze of all participants of the networked experiment in demos/lsl, as recorded at one of the computers.

Put that recording in data/recordings, like others. The times of gaze from the other computers were already converted to
the clock of this computer during the experiment.
"""
import matplotlib.pyplot as plt
import numpy as np

from load_recording import analysis_folder, find_recordings
from titta import gaze_pixels, load_session
from titta.analysis import draw_dot, draw_label, find_trials, trial_image, write_video

SHOW_PATHS = True       # on the picture
SAVE_VIDEO = False      # in results/gazeVideos
FPS = 30
MAX_AGE = 50            # of the gaze that a video shows, in ms
COLORS = [(228, 26, 28), (55, 126, 184), (77, 175, 74), (152, 78, 163), (255, 127, 0), (166, 86, 40)]


def make_frames(image, scale, trial, paths):
    """The images of a video, with a dot for each participant."""
    for time in np.arange(0, trial.duration, 1000 / FPS):
        frame = image.copy()
        for (times, position), color in zip(paths.values(), COLORS):
            last = np.searchsorted(times, time, 'right') - 1
            if last >= 0 and time - times[last] <= MAX_AGE:
                draw_dot(frame, (position[last] - trial.rect[:2]) * scale, 20, color, .8)
        draw_label(frame, f'{time / 1000:.2f} s')
        yield frame


folder = analysis_folder()
for file in find_recordings(folder):
    session = load_session(file)
    if 'remote' not in session:
        print(f'{file.name} is not a recording of the networked experiment')
        continue
    for trial in find_trials(session, file.stem):
        print(trial.id)
        # Time from stimulus onset in ms, and position on the screen
        gaze = session.data.gaze
        sources = {'this computer': (gaze, gaze.system_time_stamp, session)}
        for remote in session.remote:
            sources[remote.host] = remote.gaze, remote.gaze.local_system_time_stamp, remote.calibrated_eyes
        paths = {}
        for name, (gaze, times, eyes) in sources.items():
            during = (times >= trial.start) & (times < trial.end)
            position, _, _ = gaze_pixels(gaze, trial.resolution, eyes)
            paths[name] = (times[during] - trial.start) / 1000, position[during]

        fig, axes = plt.subplots(2, sharex=True, num=trial.id)
        for (name, (times, position)), color in zip(paths.items(), COLORS):
            for k, ax in enumerate(axes):
                ax.plot(times, position[:, k], color=np.array(color) / 255, label=name)
        axes[0].set(ylabel='Horizontal position (pixels)')
        axes[1].set(ylabel='Vertical position (pixels)', xlabel='Time since stimulus onset (ms)')
        axes[0].legend()

        image, scale = trial_image(trial, folder / 'stimuli')
        if SHOW_PATHS:
            left, top, right, bottom = trial.rect
            plt.figure(f'{trial.id} {trial.name}')
            plt.imshow(image, extent=(left, right, bottom, top))
            for (name, (_, position)), color in zip(paths.items(), COLORS):
                plt.plot(*position.T, color=np.array(color) / 255, label=name)
            plt.axis((left, right, bottom, top))
            plt.legend()
        if SAVE_VIDEO:
            out = folder / 'results/gazeVideos'
            out.mkdir(parents=True, exist_ok=True)
            write_video(out / f'{trial.id}.mp4', FPS, make_frames(image, scale, trial, paths))
        plt.show()
