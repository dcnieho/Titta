"""Heatmaps of fixations or gaze samples."""
import numpy as np

from .trials import average_eyes


class Heatmap:
    """Gaze of one or more participants on a stimulus.

    Each fixation or sample is a Gaussian, with a standard deviation of ``sigma`` degrees at a viewing
    distance of ``distance`` cm.

    :param trials: the trials with this stimulus. They can differ in screen size and sampling frequency.
    :param size: width and height of the map, for example those of the image.
    :param source: ``'fixations'`` or ``'samples'``.
    :param grid_step: 0 is exact. With a larger number, such as 4, gaze is first added up on a grid with this distance in
        pixels, which is faster if there are many samples.
    """

    def __init__(self, trials, size, source='fixations', distance=65, sigma=1, grid_step=0):
        if source not in ('fixations', 'samples'):
            raise ValueError("The source should be 'fixations' or 'samples'.")
        if not (distance > 0 and 0 < sigma < 180 and grid_step >= 0):
            raise ValueError('Distance and sigma should be positive.')
        self.size = tuple(size)
        self.grid_step = grid_step
        self.duration = max((t.duration for t in trials), default=0)       # ms
        subjects = [t.subject for t in trials]
        self.subjects = list(dict.fromkeys(subjects))
        parts = []
        for trial in trials:
            if trial.screen_size is None:
                raise ValueError(f'The size of the screen of {trial.id} is not in the recording. Set trial.screen_size, or SCREEN_SIZE in '
                                 'load_recording.py for the example scripts.')
            events = _sample_events(trial) if source == 'samples' else _fixation_events(trial)
            start, end = np.maximum(events[:, 0], 0), np.minimum(events[:, 1], trial.duration)
            rect = trial.rect
            scale = np.array(self.size) / (rect[2:] - rect[:2])
            pixels = 2 * distance * np.tan(np.radians(sigma / 2)) * trial.resolution[0] / (trial.screen_size[0] / 10)
            fixed = [self.subjects.index(trial.subject), subjects.count(trial.subject), *(pixels * scale)]
            events = np.column_stack([start, end, (events[:, 2:4] - rect[:2]) * scale, np.tile(fixed, (len(events), 1))])
            parts.append(events[np.isfinite(events).all(axis=1) & (end > start)])
        # start, end (ms), x, y, participant, number of trials of this participant, and the sigma in x and y
        self._events = np.concatenate(parts) if parts else np.empty((0, 8))

    def map(self, start=0, end=np.inf, weight_duration=True, normalize=True):
        """The heatmap (height by width) from start to end in ms, and the number of participants with gaze in it.

        A fixation or sample only counts for the part that is within this period. With ``weight_duration``, its
        weight is its duration. With ``normalize``, all participants have the same total weight. Otherwise, the map
        is the average of the participants, in which those with missing data count less. It then adds up to the mean
        time in ms that they looked at the image.
        """
        events = self._events
        weight = np.minimum(events[:, 1], end) - np.maximum(events[:, 0], start)
        events, weight = events[weight > 0], weight[weight > 0]
        out = np.zeros(self.size[::-1])
        if not len(weight):
            return out, 0
        if not weight_duration:
            weight = np.ones_like(weight)
        _, subject = np.unique(events[:, 4], return_inverse=True)
        count = subject.max() + 1
        if normalize:
            weight = weight / np.bincount(subject, weight)[subject] / count
        else:
            weight = weight / events[:, 5] / len(self.subjects)
        for sigma in np.unique(events[:, 6:], axis=0):
            same = (events[:, 6:] == sigma).all(axis=1)
            out += gaussian_map(self.size, events[same, 2:4], weight[same], sigma, self.grid_step)
        return out, int(count)

    def video(self, image, colors=None, fps=30, window=100, timecode=True, opacity=.75, threshold=.05):
        """Yield the frames of a video, for :func:`titta.analysis.write_video`.

        Each frame shows the last ``window`` ms, or everything so far if this is None. The
        colors have the same meaning in the whole video.
        """
        times = np.minimum(np.arange(1, np.ceil(self.duration * fps / 1000) + 1) * 1000 / fps, self.duration)

        def at(time):
            return self.map(0, time) if window is None else self.map(max(0, time - window), time, normalize=False)
        peak = max((at(t)[0].max() for t in times), default=0)
        from .drawing import draw_label
        for t in times:
            values, count = at(t)
            frame = overlay(image, values, peak, colors, opacity, threshold)
            if timecode:
                draw_label(frame, f'{t / 1000:.2f} s   n={count}')
            yield frame


def _fixation_events(trial):
    fix = trial.fixations
    if fix is None:
        raise ValueError(f'The fixations of {trial.id} are not known.')
    return np.column_stack([fix.FixStart, fix.FixStart + fix.FixDur, fix.XPos, fix.YPos])


def _sample_events(trial):
    samples = trial.samples[trial.samples.time >= 0]
    time = samples.time.to_numpy()
    # A sample lasts until the next one, but not longer than normal if samples are missing
    end = time + 1000 / trial.frequency
    end[:-1] = np.minimum(end[:-1], time[1:])
    return np.column_stack([time, end, average_eyes(samples)])


def gaussian_map(size, xy, weights, sigma, grid_step=0):
    """Sum of Gaussians at positions ``xy``, for the center of each pixel. ``size`` is (width, height)."""
    xy, weights = np.asarray(xy, float).reshape(-1, 2), np.asarray(weights, float)
    sigma = np.broadcast_to(np.asarray(sigma, float), 2)
    if grid_step:
        # Divide each point over the four nearest nodes of the grid. It extends beyond the image, so
        # that gaze just outside it counts too
        pad = np.ceil(4 * sigma / grid_step).astype(int) + 1
        shape = np.ceil(np.array(size) / grid_step).astype(int) + 2 * pad + 1
        position = xy / grid_step + pad
        node = np.floor(position).astype(int)
        ok = ((node >= 0) & (node < shape - 1)).all(axis=1)
        node, rest, weights = node[ok], position[ok] - node[ok], weights[ok]
        grid = np.zeros(shape)
        for dx in (0, 1):
            for dy in (0, 1):
                part = weights * (1 - abs(rest[:, 0] - dx)) * (1 - abs(rest[:, 1] - dy))
                np.add.at(grid, (node[:, 0] + dx, node[:, 1] + dy), part)
        nodes = np.argwhere(grid)
        weights, xy = grid[tuple(nodes.T)], (nodes - pad) * grid_step
    # A Gaussian is the product of one in x and one in y, so one matrix product adds up many of them
    out = np.zeros((size[1], size[0]))
    if not len(weights):
        return out
    # Further away than 8 sigma, Gaussians are smaller than the rounding error of these numbers
    low = np.clip(np.floor(xy.min(axis=0) - 8 * sigma), 0, size).astype(int)
    high = np.clip(np.ceil(xy.max(axis=0) + 8 * sigma), 0, size).astype(int)
    x, y = (np.arange(a, b) + .5 for a, b in zip(low, high))
    area = out[low[1]:high[1], low[0]:high[0]]
    for k in range(0, len(weights), 512):
        part = slice(k, k + 512)
        gx = np.exp(-.5 * ((x - xy[part, :1]) / sigma[0]) ** 2)
        gy = np.exp(-.5 * ((y - xy[part, 1:]) / sigma[1]) ** 2)
        area += gy.T @ (gx * weights[part, None])
    return out / (2 * np.pi * sigma.prod())


def overlay(image, values, peak=None, colors=None, opacity=.75, threshold=.05):
    """Draw a heatmap on an image.

    ``peak`` is the value with the last color, by default the highest one. Where values are below the fraction
    ``threshold`` of it, the image stays as it is. ``colors`` is an array of colors (n by 3, from 0 to 1).
    """
    peak = values.max() if peak is None else peak
    image = image.copy()
    colored = values >= threshold * peak
    if peak <= 0 or not colored.any():
        return image
    if colors is None:
        from matplotlib import colormaps
        colors = colormaps['turbo'](np.arange(256))[:, :3]
    v = np.minimum(1, values[colored] / peak)
    alpha = opacity * v[:, None]
    rgb = np.asarray(colors)[np.floor(v * (len(colors) - 1) + .5).astype(int)]
    image[colored] = np.rint(image[colored] * (1 - alpha) + 255 * rgb * alpha)
    return image
