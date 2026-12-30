"""Plots of the gaze and fixations of a trial."""
import numpy as np

_COLORS = 'tab:red', 'tab:blue'
_RAW = 'gaze below fixations'


def plot_trial(trial, image=None, figure=None):
    """Plot gaze position and pupil size over time, and fixations and gaze on the screen.

    ``image`` is the stimulus, see :func:`titta.analysis.trial_image`. Zooming in on a period in the plots over time also
    limits the plots of the screen to that period. :func:`add_gaze_button` adds a button to show the gaze below the fixations
    too. Returns the matplotlib figure.
    """
    if figure is None:
        from matplotlib import pyplot as plt
        figure = plt.figure(figsize=(16, 9))
    s, fix = trial.samples, trial.fixations
    time = s.time.to_numpy() / 1000
    width, height = trial.resolution
    rows = figure.add_gridspec(3, 1, hspace=.12, left=.07, right=.97, top=.94, bottom=.57)
    ax_x = figure.add_subplot(rows[0])
    ax_y = figure.add_subplot(rows[1], sharex=ax_x)
    ax_pupil = figure.add_subplot(rows[2], sharex=ax_x)
    columns = figure.add_gridspec(1, 2, left=.07, right=.97, top=.47, bottom=.06)
    ax_fix = figure.add_subplot(columns[0])
    ax_gaze = figure.add_subplot(columns[1], sharex=ax_fix, sharey=ax_fix)
    for axes in (ax_x, ax_y):
        axes.tick_params(labelbottom=False)

    for eye, color in zip(('left', 'right'), _COLORS):
        for axes, name in ((ax_x, 'x'), (ax_y, 'y'), (ax_pupil, 'pupil')):
            axes.plot(time, s[f'{eye}_{name}'], color=color, linewidth=1, label=eye)
    if fix is not None:
        for axes, name in ((ax_x, 'XPos'), (ax_y, 'YPos')):
            axes.hlines(fix[name], fix.FixStart / 1000, fix.FixEnd / 1000, color='black', linewidth=2, zorder=3)
    ax_x.set(ylabel='x (pixels)', ylim=(0, width), title=f'subject {trial.subject}, trial {trial.run}, stimulus {trial.name}')
    ax_y.set(ylabel='y (pixels)', ylim=(height, 0))
    ax_pupil.set(ylabel='pupil (mm)', xlabel='time from stimulus onset (s)')
    if len(time) > 1:
        ax_x.set_xlim(time[0], time[-1])
    ax_x.legend(loc='upper right', ncols=2)

    for axes in (ax_fix, ax_gaze):
        if image is not None:
            left, top, right, bottom = trial.rect
            axes.imshow(image, extent=(left, right, bottom, top))
        axes.set(xlim=(0, width), ylim=(height, 0), xlabel='x (pixels)', aspect='equal')
    ax_fix.set(title='fixations', ylabel='y (pixels)')
    ax_gaze.set(title='gaze samples')
    gaze = [(ax_gaze.plot([], [], color=color, linewidth=1)[0], s[[f'{eye}_x', f'{eye}_y']].to_numpy())
            for eye, color in zip(('left', 'right'), _COLORS)]
    gaze += [(ax_fix.plot([], [], color=color, linewidth=1, alpha=.45, gid=_RAW, visible=False)[0], xy)
             for (_, xy), color in zip(gaze, _COLORS)]
    path = ax_fix.plot([], [], 'o-', color='tab:blue', markerfacecolor='lime', markeredgecolor='black', markersize=6)[0]

    def show_period(axes):
        start, end = axes.get_xlim()
        first, last = np.searchsorted(time, (start, end), 'left')
        for line, xy in gaze:
            line.set_data(*xy[max(first - 1, 0):last + 1].T)
        if fix is not None:
            visible = fix[(fix.FixEnd / 1000 >= start) & (fix.FixStart / 1000 <= end)]
            path.set_data(visible.XPos, visible.YPos)
        figure.canvas.draw_idle()
    ax_x.callbacks.connect('xlim_changed', show_period)
    show_period(ax_x)
    return figure


def add_gaze_button(figure):
    """Add a button to a figure of :func:`plot_trial`, that shows or hides the gaze below the fixations.

    Returns the button. Keep it, as matplotlib buttons stop working when they are no longer used.
    """
    from matplotlib.widgets import Button
    lines = figure.findobj(lambda artist: artist.get_gid() == _RAW)
    button = Button(figure.add_axes((.47, .485, .06, .03)), 'show gaze')

    def toggle(_):
        visible = not lines[0].get_visible()
        for line in lines:
            line.set_visible(visible)
        button.label.set_text('hide gaze' if visible else 'show gaze')
        figure.canvas.draw_idle()
    button.on_clicked(toggle)
    return button
