"""Show gaze and fixations of each trial. Run b_detFix.py first.

Press a key to go to the next trial, and close the window to stop. The button shows the gaze below the fixations. When you zoom in on a period in the upper plots, the
lower ones show only that period. If d_drawAOIs.py has run, the areas of interest are shown too.
"""
from matplotlib import pyplot as plt

from load_recording import analysis_folder, load_trials
from titta.analysis import add_gaze_button, load_image, plot_trial, trial_image

SHOW = True
SAVE = False        # save the plots to results/diagnostics

folder = analysis_folder()
out = folder / 'results/diagnostics'
if SAVE:
    out.mkdir(parents=True, exist_ok=True)

figure = plt.figure(figsize=(16, 9))
closed = []
figure.canvas.mpl_connect('close_event', closed.append)
for trial in load_trials(folder, fixations=True):
    print(trial.id)
    with_aois = folder / 'results/AOImasks' / trial.name
    try:
        image = load_image(with_aois) if with_aois.is_file() else trial_image(trial, folder / 'stimuli')[0]
    except FileNotFoundError as e:
        print(e)
        image = None
    figure.clear()
    plot_trial(trial, image, figure)
    if SAVE:
        figure.savefig(out / f'{trial.id}.png', dpi=120)
    if SHOW:
        button = add_gaze_button(figure)
        figure.canvas.draw_idle()
        while not closed and not plt.waitforbuttonpress(.5):    # True after a key, False after a mouse button
            pass
    if closed:
        break
plt.close(figure)
