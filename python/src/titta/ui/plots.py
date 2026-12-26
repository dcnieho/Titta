"""Plots of validation data."""
import numpy as np

from . import shapes
from .button import Button
from .plot_data import VIEWS, limits, prepare


class ValidationPlots:
    """One panel for each of horizontal and vertical position, pupil size and eye openness.

    ``setup`` are the settings, ``settings.ui.plot`` or ``settings.ui.advcal.plot``.
    ``resolution`` is that of the window of the participant. With ``tracker_space``, the
    positions of the points on the screen are not those of the eye tracker.
    ``data`` is None if there is nothing to show, and nothing else can then be used.
    """

    def __init__(self, canvas, validation, setup, display_area, resolution, margins, advanced=False, tracker_space=False,
                 button_style=None):
        self.data = prepare(validation, display_area, resolution, advanced)
        self.view = 'off'
        if self.data is None:
            return
        self.axes = limits(self.data, resolution)
        self._canvas = canvas
        self._setup = setup
        self._advanced = advanced
        self._layout_buttons(margins, button_style or setup.ax.axis_lbl)
        self._texts = {view: self._make_texts(view, resolution, tracker_space) for view in VIEWS}
        self._info = None
        if tracker_space:
            top = self.val_sel.rect[1]
            self._info = canvas.text('Shown gaze positions are in tracker space', setup.ax.val_lbl, setup.ax.axis_lbl.color,
                                     x_align='left', y_align='top').move(10, top)
        self.panels = self._layout_panels()
        self._meshes = {view: self._make_meshes(view, resolution) for view in VIEWS}
        for view in VIEWS:
            self._place_texts(view)

    def toggle(self):
        """Show the other view."""
        self.view = 'all' if self.view == 'off' else 'off'

    def _layout_buttons(self, margins, style):
        """At the top right."""
        canvas, setup = self._canvas, self._setup
        self.exit, self.val_sel = (Button(canvas, b, style, margins) for b in (setup.but.exit, setup.but.val_sel))
        top, right = .02 * canvas.size[1], canvas.size[0] - 5
        for button in (self.exit, self.val_sel):
            w, h = button.size
            button.rect = (right - w, top, right, top + h)
            right -= w + 15

    # ---- text ----

    def _make_texts(self, view, resolution, tracker_space):
        text, ax = self._canvas.text, self._setup.ax
        names = self.data.vars
        labels = ax.axis_lbls.full if view == 'all' else ax.axis_lbls.offset
        in_pixels = view == 'all' and not tracker_space
        points = self.data.points * (resolution if in_pixels else 1)
        decimals = 0 if in_pixels else 2
        return {
            'ticks': {n: [text(s, ax.tick_lbl) for s in self.axes[view][n].labels()] for n in 't' + names},
            'x': text(ax.axis_lbls.x, ax.axis_lbl),
            'y': [text(s, ax.axis_lbl, x_layout='center', angle=-90) for _, s in zip(names, labels)],
            'points': [text(f'{i} @ ({x:.{decimals}f},{y:.{decimals}f})', ax.val_lbl)
                       for i, (x, y) in zip(self.data.point_ids, points)]}

    def _place_texts(self, view):
        ax, axes, texts = self._setup.ax, self.axes[view], self._texts[view]
        half, tick_pad = ax.line_width / 2, ax.tick_lbl.pad
        left, _, right, bottom = self.panels[-1]
        widest = max(t.size[0] for n in self.data.vars for t in texts['ticks'][n])
        for panel, name, label in zip(self.panels, self.data.vars, texts['y']):
            for text, value in zip(texts['ticks'][name], axes[name].ticks):
                y = self._to_pixels(view, name, panel, axes['t'].limits[0], value)[1]
                text.center_on(left - half - tick_pad - text.size[0] / 2, y)
            label.center_on(left - half - tick_pad - widest - ax.axis_lbl.pad - label.size[0] / 2, (panel[1] + panel[3]) / 2)
        height = max(t.size[1] for t in texts['ticks']['t'])
        for text, value in zip(texts['ticks']['t'], axes['t'].ticks):
            x = self._to_pixels(view, self.data.vars[-1], self.panels[-1], value, axes[self.data.vars[-1]].limits[0])[0]
            text.center_on(x, bottom + half + tick_pad + text.size[1] / 2)
        texts['x'].center_on((left + right) / 2, bottom + half + tick_pad + height + ax.axis_lbl.pad + texts['x'].size[1] / 2)
        for text, times in zip(texts['points'], self.data[view].collect_ts):
            x = self._to_pixels(view, 'x', self.panels[0], times.mean(), 0)[0]
            text.center_on(x, self.panels[0][1] - ax.val_lbl.pad - text.size[1] / 2)

    # ---- panels ----

    def _layout_panels(self):
        """Rectangles of the panels. They are the same for both views, so that they do not jump."""
        (width, height), setup, ax = self._canvas.size, self._setup, self._setup.ax
        left, right, top, bottom = np.multiply(setup.scr_margins, (width, width, height, height))
        # Enough space for the point labels below the buttons, and for the labels of the time axis
        texts = self._texts.values()
        top = max(top, self.exit.rect[3] + 5 + max(t.size[1] for x in texts for t in x['points']) + ax.val_lbl.pad)
        bottom = max(bottom, ax.line_width / 2 + ax.tick_lbl.pad + max(t.size[1] for x in texts for t in x['ticks']['t'])
                     + ax.axis_lbl.pad + max(x['x'].size[1] for x in texts))
        label_space = max(
            ax.line_width / 2 + ax.tick_lbl.pad + max(t.size[0] for n in self.data.vars for t in texts['ticks'][n])
            + ax.axis_lbl.pad + max(t.size[0] for t in texts['y']) for texts in self._texts.values())
        n = len(self.data.vars)
        pad = height * setup.panel_pad
        used = width - left - right
        x = (width - used) / 2
        h = (height - top - bottom - (n - 1) * pad) / n
        return [(x + label_space, top + k * (h + pad), x + used, top + k * (h + pad) + h) for k in range(n)]

    def _to_pixels(self, view, name, panel, t, value):
        (t0, t1), (v0, v1) = self.axes[view]['t'].limits, self.axes[view][name].limits
        l, top, r, bottom = panel
        return l + (np.asarray(t) - t0) / (t1 - t0) * (r - l), bottom - (np.asarray(value) - v0) / (v1 - v0) * (bottom - top)

    def _make_meshes(self, view, resolution):
        """Everything that is not text."""
        setup, ax, data, axes = self._setup, self._setup.ax, self.data[view], self.axes[view]
        panels = dict(zip(self.data.vars, self.panels))
        out = [shapes.rects(self.panels, ax.bg_color)]
        if view == 'all':
            if not self._advanced:
                # When the data were collected that were used
                out.append(shapes.rects([(self._point(view, 'x', p, a, 0, 0), p[1], self._point(view, 'x', p, b, 0, 0), p[3])
                                         for a, b in data.collect_ts for p in self.panels], ax.highlight_color))
            for k, name in enumerate('xy'):
                # Position of the points
                lines = [np.stack(self._to_pixels(view, name, panels[name], times, [p[k] * resolution[k]] * 2), 1)
                         for times, p in zip(data.point_ts, self.data.points)]
                out.append(shapes.lines(lines, setup.dot_pos_line.width, setup.dot_pos_line.color))
        else:
            for name in 'xy':
                # No offset
                l, _, r, _ = panel = panels[name]
                y = self._point(view, name, panel, 0, 0, 1)
                on, off = setup.reference_line.stipple
                starts = np.arange(l, r, on + off)
                stipple = np.stack([starts, np.full_like(starts, y), np.minimum(starts + on, r), np.full_like(starts, y)], 1)
                out.append(shapes.lines(stipple, setup.reference_line.width, setup.reference_line.color))
        colors = dict(zip(('left', 'right'), setup.eye_colors))
        for name, panel in panels.items():
            for eye, values in zip(self.data.eyes, data[name]):
                points = np.stack(self._to_pixels(view, name, panel, data.t, values), 1)
                out.append(shapes.lines(line_segments(points, panel, setup.line_width), setup.line_width, colors[eye]))
        # Axes, with ticks to the inside
        length = ax.tick_length * self._canvas.size[1]
        lines = []
        for name, (l, t, r, b) in panels.items():
            lines += [(l, t, l, b), (l, b, r, b)]
            x = self._to_pixels(view, name, (l, t, r, b), axes['t'].ticks, 0)[0]
            y = self._to_pixels(view, name, (l, t, r, b), 0, axes[name].ticks)[1]
            lines += [(v, b, v, b - length) for v in x] + [(l, v, l + length, v) for v in y]
        # In the middle of pixels, so that lines of one pixel are sharp
        out.append(shapes.lines(np.floor(lines) + .5, ax.line_width, ax.line_color))
        return shapes.join(out)

    def _point(self, view, name, panel, t, value, axis):
        return float(self._to_pixels(view, name, panel, t, value)[axis])

    # ---- drawing ----

    def draw(self, mouse):
        """Draw everything on top of the background color of the settings."""
        canvas, texts = self._canvas, self._texts[self.view]
        canvas.fill(self._setup.bg_color)
        canvas.draw(self._meshes[self.view])
        for group in (*texts['ticks'].values(), texts['y'], texts['points'], [texts['x']]):
            for text in group:
                text.draw()
        self.exit.draw(mouse)
        self.val_sel.draw(mouse, self.view == 'all')
        if self._info is not None:
            self._info.draw()


def show_plots(ui, validation, advanced=False, draw=lambda: None):
    """Show the plots of a validation until the operator returns. Returns a status if the entire interface should be closed.

    ``draw`` is called in each frame, after the window of the participant is filled.
    """
    settings, tracker = ui.settings, ui.tracker
    setup = settings.ui.advcal.plot if advanced else settings.ui.plot
    color = settings.advcal.bg_color if advanced else settings.ui.val.bg_color
    plots = ValidationPlots(ui.operator, validation, setup, tracker.geom.display_area, ui.participant.size, settings.ui.button.margins,
                            advanced, not advanced and settings.cal.point_pos_tracker_space is not None)
    if plots.data is None:
        return None
    ui.input.reset()
    mouse = ui.input.mouse
    while True:
        if ui.has_operator:
            ui.participant.fill(color)
            draw()
        plots.draw(mouse)
        ui.flip()
        events = ui.input.read()
        mouse = events.mouse
        ui.update_cursor(mouse, [plots.exit.rect, plots.val_sel.rect])
        status = ui.shortcuts(events)
        if status is not None:
            return status
        if events.clicked:
            leave, toggle = plots.exit.contains(mouse), plots.val_sel.contains(mouse)
        else:
            leave, toggle = (b.accelerator in events.keys for b in (plots.exit, plots.val_sel))
        if leave:
            return None
        if toggle:
            plots.toggle()


def line_segments(points, panel, width):
    """Segments of the line through points, as far as they are inside a rectangle.

    A single sample between missing ones becomes a short line, so that it is visible.
    """
    points = np.asarray(points, np.float64)
    finite = np.isfinite(points).all(1)
    start, end = points[:-1], points[1:]
    use = finite[:-1] & finite[1:]
    start, end = start[use], end[use]
    # Liang-Barsky: which part of each segment is inside
    first, last = np.zeros(len(start)), np.ones(len(start))
    along = end - start
    with np.errstate(divide='ignore', invalid='ignore'):
        for k in (0, 1):
            a, b = (panel[k] - start[:, k]) / along[:, k], (panel[k + 2] - start[:, k]) / along[:, k]
            flat = along[:, k] == 0
            inside = (start[:, k] >= panel[k]) & (start[:, k] <= panel[k + 2])
            first = np.maximum(first, np.where(flat, np.where(inside, 0, 2), np.minimum(a, b)))
            last = np.minimum(last, np.where(flat, 1, np.maximum(a, b)))
    use = first <= last
    start, along, first, last = start[use], along[use], first[use, None], last[use, None]
    out = np.stack([start + along * first, start + along * last], 1)

    padded = np.concatenate([[False], finite, [False]])
    alone = points[finite & ~padded[:-2] & ~padded[2:]]
    alone = alone[_contains(panel, alone)]
    dots = np.stack([alone - [width / 2, 0], alone + [width / 2, 0]], 1)
    return np.concatenate([out, dots])


def _contains(rect, points):
    x, y = points.T
    l, t, r, b = rect
    return (x >= l) & (x <= r) & (y >= t) & (y <= b)
