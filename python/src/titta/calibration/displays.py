"""Displays to show calibration points with, for ``settings.cal.draw_function`` and ``settings.advcal.draw_function``.

These can be used in experiments, and also serve as examples for making your own. They use
nothing of Titta itself, only stimuli of PsychoPy. What a display is asked to do is
described under "Your own calibration display" in README.md. Any of these classes can also
be the base of your own.

Positions are in pixels from the center of the window, with y upward, and sizes in pixels.
Times are in seconds. Colours are (red, green, blue), 0 to 255, or a name.
"""
import math
import time
from dataclasses import dataclass
from typing import Any

import numpy as np

from ..checked import Checked


def _is_off(elapsed, blink_interval):
    """While blinking, it is off during the first half of each blink."""
    return blink_interval > 0 and elapsed / blink_interval / 2 % 1 <= .5


def _pulse(elapsed, period):
    """From 1 to 0 and back in each period."""
    return math.cos(elapsed / period * 2 * math.pi) / 2 + .5


@dataclass(eq=False)
class AnimatedDisplay(Checked):
    """A fixation point that moves to each next point, shrinks there, and then pulsates until data were collected.

    It blinks if the operator wants to do a point again. Data collection can start once the
    point has arrived. Change what it does by naming settings, for example
    ``AnimatedDisplay(move_time=.5, do_oscillate=False)``, or by assigning to them later.
    """

    covers_window = True    # hide everything else in the window while a point is shown, see README.md

    do_shrink: bool = True
    shrink_time: float = .5
    do_move: bool = True
    move_time: float = 1                # for the width of the screen, shorter moves take proportionally less
    move_with_acceleration: bool = True     # accelerate until halfway, and then slow down
    do_oscillate: bool = True
    oscillate_period: float = 1.5
    blink_interval: float = .3          # how long it is off, and on
    blink_count: int = 2
    back_size_blink: float = 35         # diameters of the disc
    back_size_max: float = 50           # while moving
    back_size_max_osc: float = 35       # while pulsating
    back_size_min: float = 15
    front_size: float = 5               # of the dot in the middle, and thickness of the cross
    back_color: Any = (0, 0, 0)
    front_color: Any = (255, 255, 255)

    def __post_init__(self):
        self._point = FixationPoint()
        self.reset()

    def reset(self):
        """Forget where the point was, so that it does not move from there to the next one."""
        self._state = None      # 'moving', 'shrinking', 'waiting' or 'blinking'
        self._start = None      # time at which this state started
        self._from = self._pos = None
        self._move_duration = None

    def __call__(self, win, command, point_id, pos, tick, stage):
        # Both mean that the point should not move from where it is now to the next one
        if command in ('sequence_cleanup', 'full_cleanup'):
            self.reset()
            return
        now = time.perf_counter()
        if command == 'new' or self._state is None:
            self._from, self._pos = self._pos, pos
            distance = 0 if self._from is None else math.dist(self._from, pos)
            if self.do_move and self.move_time > 0 and distance > 0:
                self._move_duration = self.move_time * distance / win.size[0]
                self._enter('moving', now)
            else:
                self._arrive(now)
        elif command == 'redo':
            self._enter('blinking', now)
        else:
            duration = {'moving': self._move_duration, 'blinking': self.blink_interval * self.blink_count * 2,
                        'shrinking': self.shrink_time}.get(self._state, math.inf)
            if now - self._start > duration:
                if self._state == 'shrinking':
                    self._enter('waiting', now)
                else:
                    self._arrive(now)
        elapsed = now - self._start
        if self._state != 'blinking' or not _is_off(elapsed, self.blink_interval):
            self.draw_point(win, self._current_pos(elapsed), self._current_size(elapsed))
        # The participant should not be measured while the point is on its way
        return self._state in ('shrinking', 'waiting')

    def draw_point(self, win, pos, size):
        """Draw the point. Replace this in your own class to show something else in the same way."""
        self._point.draw(win, pos, size, self.front_size, self.back_color, self.front_color)

    def _enter(self, state, now):
        self._state, self._start = state, now

    def _arrive(self, now):
        self._enter('shrinking' if self.do_shrink and self.shrink_time > 0 else 'waiting', now)

    def _current_pos(self, elapsed):
        if self._state != 'moving':
            return self._pos
        done = min(elapsed / self._move_duration, 1)
        if self.move_with_acceleration:
            done = 2 * done ** 2 if done < .5 else 1 - 2 * (1 - done) ** 2
        return tuple(a + (b - a) * done for a, b in zip(self._from, self._pos))

    def _current_size(self, elapsed):
        if self._state == 'moving':
            return self.back_size_max
        if self._state == 'shrinking':
            return self.back_size_max + (self.back_size_min - self.back_size_max) * min(elapsed / self.shrink_time, 1)
        if self._state == 'blinking':
            return self.back_size_blink
        if not self.do_oscillate or not self.oscillate_period > 0:
            return self.back_size_min
        # Start small after shrinking, else big
        phase = _pulse(elapsed, self.oscillate_period)
        fraction = 1 - phase if self.do_shrink else phase
        return self.back_size_min + fraction * (self.back_size_max_osc - self.back_size_min)


@dataclass(eq=False)
class MultiTargetDisplay(Checked):
    """Shows several fixation points at the same time, of which the active one pulsates.

    :class:`titta.calibration.MultiStepController` uses this to show all points of a step, and
    activates the one that the participant looks at. Data collection can always start.
    """

    covers_window = True

    do_oscillate: bool = True
    oscillate_period: float = 1.5
    back_size_max: float = 35           # diameters of the disc
    back_size_min: float = 15
    front_size: float = 5               # of the dot in the middle, and thickness of the cross
    back_color: Any = (0, 0, 0)
    front_color: Any = (255, 255, 255)

    def __post_init__(self):
        self._point = FixationPoint()
        self.reset()

    def reset(self):
        """Remove all points."""
        self._positions = {}            # of all points, by their ID
        self._hidden = set()
        self._active = None
        self._start = None              # time at which the active point started to pulsate

    def set_points(self, point_ids, positions):
        """Show these points instead of the current ones. ``positions`` are in pixels from the center of the window."""
        if len(point_ids) != len(positions):
            raise ValueError('Each point needs an ID and a position.')
        self.reset()
        self._positions = {p: tuple(pos) for p, pos in zip(point_ids, positions)}

    def set_active_point(self, point_id):
        """The point that pulsates, None for none. A point that is not shown here is ignored."""
        if point_id is None:
            self._active = None
        elif point_id != self._active and point_id in self._positions:
            self._active, self._start = point_id, time.perf_counter()

    def hide_point(self, point_id):
        """Do not show this point, until :meth:`show_point` is called."""
        self._hidden.add(point_id)

    def show_point(self, point_id=None):
        """Show a point again after :meth:`hide_point`, or all points."""
        if point_id is None:
            self._hidden.clear()
        else:
            self._hidden.discard(point_id)

    def __call__(self, win, command, point_id, pos, tick, stage):
        if command in ('sequence_cleanup', 'full_cleanup'):
            self.reset()
            return
        if command == 'new' and point_id is not None:
            if point_id not in self._positions:     # for example when the operator asks for a point
                self.set_points([point_id], [pos])
            self.set_active_point(point_id)
        elif command == 'redo':
            self._start = time.perf_counter()
        for p, position in self._positions.items():
            if p not in self._hidden:
                self.draw_point(win, position, self._current_size(p))
        return True

    def draw_point(self, win, pos, size):
        """Draw one point. Replace this in your own class to show something else."""
        self._point.draw(win, pos, size, self.front_size, self.back_color, self.front_color)

    def _current_size(self, point_id):
        if point_id != self._active or not self.do_oscillate or not self.oscillate_period > 0:
            return self.back_size_min
        phase = _pulse(time.perf_counter() - self._start, self.oscillate_period)
        return self.back_size_min + (1 - phase) * (self.back_size_max - self.back_size_min)


class ImageDisplay(Checked):
    """Shows images or animated GIFs at each point, one after the other and then again.

    ``files`` are one or more names of image files. ``durations`` tells how long each is
    shown, in seconds: one number for all, or a list with one for each image, counting each
    frame of an animated GIF or TIFF as an image. By default, it is what the files say.
    ``scales`` changes the size, in the same way. Images are never made larger than they are,
    nor larger than the screen.

    The image blinks if the operator wants to do a point again. Data collection can start
    unless it blinks. With ``restart_for_each_point=False``, the animation continues from one
    point to the next.
    """

    covers_window = True

    def __init__(self, files, durations=None, scales=1, *, restart_for_each_point=True, blink_interval=.3, blink_count=2):
        from PIL import Image, ImageSequence    # part of PsychoPy
        self.restart_for_each_point = restart_for_each_point
        self.blink_interval = blink_interval
        self.blink_count = blink_count
        self._images = []
        in_files = []
        for file in [files] if isinstance(files, str) or hasattr(files, '__fspath__') else files:
            with Image.open(file) as image:
                # Other files can also contain several images, such as a photo with a preview. Then use the first
                for frame in ImageSequence.Iterator(image) if image.format in ('GIF', 'TIFF') else [image]:
                    in_files.append(frame.info.get('duration', 0) / 1000)   # is in ms
                    self._images.append(_to_rgba(frame))
        n = len(self._images)
        if not n:
            raise ValueError('Provide at least one image.')
        if durations is None:
            durations = in_files if n > 1 else 1
            if not np.all(durations):
                raise ValueError('Provide durations, as not all of these files contain how long their images should be shown.')
        self.durations = self._one_per_image(durations, 'duration')
        self.scales = self._one_per_image(scales, 'scale')
        self._stimuli = []
        self.reset()

    def _one_per_image(self, values, name):
        values = np.ravel(values).astype(float)
        if len(values) == 1:
            values = np.repeat(values, len(self._images))
        if len(values) != len(self._images) or not (values > 0).all():
            raise ValueError(f'Provide one {name} above 0 for all images, or one for each of the {len(self._images)} images. '
                             'Each frame of an animated GIF or TIFF counts as an image.')
        return values

    def reset(self):
        """Start with the first image at the next point, and remove the images from the window."""
        self._pos = self._start = self._blink_start = None
        self._stimuli = []

    def load(self, win):
        """Prepare the images for this window. That is otherwise done when the first point is shown, which then takes longer."""
        from psychopy import visual
        self._stimuli = []
        for image, scale in zip(self._images, self.scales):
            size = np.array(image.size)
            scale = min(scale, 1, *(win.size / size))
            self._stimuli.append(visual.ImageStim(win, image, units='pix', size=size * scale, interpolate=True, autoLog=False))

    def __call__(self, win, command, point_id, pos, tick, stage):
        if command == 'full_cleanup':
            self.reset()
            return
        if command == 'sequence_cleanup':       # it does not move between points anyway
            return
        if not self._stimuli or self._stimuli[0].win is not win:
            self.load(win)
        now = time.perf_counter()
        if command == 'new' or self._pos is None:
            self._pos, self._blink_start = pos, None
            if self._start is None or self.restart_for_each_point:
                self._start = now
        elif command == 'redo':
            self._blink_start = now
        elif self._blink_start is not None and now - self._blink_start > self.blink_interval * self.blink_count * 2:
            self._blink_start = None
        if self._blink_start is None:
            self.draw_image(self._stimuli[self._current_image(now)], self._pos)
        elif not _is_off(now - self._blink_start, self.blink_interval):
            self.draw_image(self._stimuli[0], self._pos)
        return self._blink_start is None

    def draw_image(self, stimulus, pos):
        """Draw one of the images, an ``ImageStim``."""
        stimulus.pos = pos
        stimulus.draw()

    def _current_image(self, now):
        ends = np.cumsum(self.durations)
        return min(int(np.searchsorted(ends, (now - self._start) % ends[-1], side='right')), len(ends) - 1)


def _to_rgba(image):
    if image.mode.startswith(('I', 'F')):   # 16 bits, or fractions. Pillow would cut off values above 255
        from PIL import Image
        values = np.asarray(image, float) / (1 if image.mode == 'F' else 65535)
        image = Image.fromarray(np.uint8(np.clip(values, 0, 1) * 255 + .5))
    return image.convert('RGBA')


class VideoDisplay(Checked):
    """Shows videos at each point, one after the other.

    ``player`` is a :class:`VideoPlayer`, which can also be set later. ``size`` is the (width,
    height) of the video, None for that of the file. With ``do_mask``, the video is round with
    a soft edge. Outside of it is ``bg_color``, which should then be the same as
    ``settings.cal.bg_color`` or ``settings.advcal.bg_color``.

    The video blinks if the operator wants to do a point again. Data collection can start
    unless it blinks. Between points the video goes on without sound. At the end, it goes back
    to its start, and stays loaded until ``player.close()``.
    """

    covers_window = True

    def __init__(self, player=None, size=None, do_mask=True, bg_color=127, blink_interval=.3, blink_count=2):
        self.player = player
        self.size = size
        self.do_mask = do_mask
        self.bg_color = bg_color
        self.blink_interval = blink_interval
        self.blink_count = blink_count
        self._mask = None
        self.reset()

    def reset(self):
        """Stop the video."""
        self.pos = None         # where the video is shown
        self._blink_start = None
        if self.player is not None:
            self.player.stop()

    def __call__(self, win, command, point_id, pos, tick, stage):
        if command == 'full_cleanup':
            self.reset()
            return
        if self.player is None:
            raise ValueError('First set the player of the VideoDisplay, a VideoPlayer.')
        if command == 'sequence_cleanup':
            self.player.muted = True
            return
        now = time.perf_counter()
        self.player.muted = False
        self.player.start()     # does nothing if it is playing
        if command == 'new':
            self.pos, self._blink_start = pos, None
        elif command == 'redo':
            self._blink_start = now
        elif self._blink_start is not None and now - self._blink_start > self.blink_interval * self.blink_count * 2:
            self._blink_start = None
        blinking = self._blink_start is not None
        if self.pos is not None and not (blinking and _is_off(now - self._blink_start, self.blink_interval)):
            self.draw_video(win, self.pos, self.size)
        return not blinking

    def draw_video(self, win, pos, size):
        """Draw the video and its mask."""
        size = self.player.draw(pos, size)
        if not self.do_mask:
            return
        if self._mask is None or self._mask.win is not win:
            from psychopy import visual
            # A mask goes from -1, transparent, to 1. This one covers what is outside of the circle
            x = np.linspace(-1, 1, 512)
            edge = np.clip((np.hypot(x, x[:, None]) - .76) / .24, 0, 1)
            self._mask = visual.GratingStim(win, tex=None, mask=2 * edge ** 2 * (3 - 2 * edge) - 1, units='pix',
                                            interpolate=True, autoLog=False)
        self._mask.setColor(self.bg_color, 'rgb255', log=False)
        self._mask.pos, self._mask.size = pos, size
        self._mask.draw()


class VideoPlayer:
    """Plays videos one after the other, in random order unless ``shuffle`` is False.

    ``files`` are one or more names of video files. All are loaded right away, for which the
    first one takes about a second, so make this before calibration starts. ``volume`` is 0 to 1.
    :meth:`close` releases the videos.
    """

    def __init__(self, win, files, volume=0, shuffle=True):
        from pathlib import Path

        from psychopy import visual
        self.files = [Path(f) for f in ([files] if isinstance(files, str) or hasattr(files, '__fspath__') else files)]
        if not self.files:
            raise ValueError('Provide at least one video.')
        for file in self.files:
            if not file.is_file():
                raise FileNotFoundError(f'There is no video file {file}')
        self.volume = volume
        self.shuffle = shuffle
        self.index = None               # which of the files is playing, None if none is
        self._muted = False
        self._last = None
        self._order = []                # of the videos to come
        self._movies = [visual.MovieStim(win, str(f), units='pix', volume=0, autoStart=False, autoLog=False) for f in self.files]
        self._sizes = [tuple(m.size) for m in self._movies]

    @property
    def is_playing(self):
        """Whether a video is playing."""
        return self.index is not None

    def start(self):
        """Start with the next video, if none is playing."""
        if self.index is None:
            self._next()

    def stop(self):
        """Stop, and start with another video the next time."""
        self._order = []
        self._stop_current()

    def close(self):
        """Release the videos. They cannot be played after this."""
        self.stop()
        movies, self._movies = self._movies, []
        for movie in movies:
            movie.unload(log=False)

    @property
    def muted(self):
        """Whether the sound is off."""
        return self._muted

    @muted.setter
    def muted(self, muted):
        if muted != self._muted:
            self._muted = muted
            self._set_volume()

    def draw(self, pos, size=None):
        """Draw the current image of the video, or that of the next one if it ended. Returns the size, by default that of the file."""
        movie = self._movies[self.index]
        # Waiting for its last two frames would take long
        if movie.isFinished or movie.movieTime >= movie.duration - 2 / movie.frameRate:
            self._stop_current()
            self._next()
            movie = self._movies[self.index]
        size = self._sizes[self.index] if size is None else tuple(size)
        if tuple(movie.size) != size:
            movie.size = size
        movie.pos = pos
        movie.draw()
        return size

    def _next(self):
        if not self._movies:
            raise RuntimeError('This VideoPlayer was closed.')
        if not self._order:
            self._order = list(range(len(self._movies)))
            if self.shuffle:
                np.random.default_rng().shuffle(self._order)
                if self._order[0] == self._last and len(self._order) > 1:   # not the same one twice in a row
                    self._order.append(self._order.pop(0))
        self.index = self._last = self._order.pop(0)
        self._movies[self.index].play(log=False)
        self._set_volume()

    def _stop_current(self):
        if self.index is not None:
            movie, self.index = self._movies[self.index], None
            movie.pause(log=False)
            movie.seek(0, log=False)

    def _set_volume(self):
        if self.index is not None:
            self._movies[self.index].volume = 0 if self._muted else self.volume


class FixationPoint:
    """Draws the fixation point that Thaler et al. (2013) recommend: a disc with a cross and a dot in it."""

    def __init__(self):
        self._stimuli = None

    def draw(self, win, pos, back_size, front_size, back_color, front_color):
        if self._stimuli is None or self._stimuli[0].win is not win:
            from psychopy import visual
            shape = {'units': 'pix', 'colorSpace': 'rgb255', 'lineColor': None, 'autoLog': False}
            self._stimuli = (visual.Circle(win, radius=.5, edges=64, **shape), visual.Rect(win, **shape),
                             visual.Rect(win, **shape), visual.Circle(win, radius=.5, edges=32, **shape))
        sizes = (back_size, back_size), (back_size, front_size), (front_size, back_size), (front_size, front_size)
        colors = back_color, front_color, front_color, back_color
        for stimulus, size, color in zip(self._stimuli, sizes, colors):
            stimulus.pos, stimulus.size, stimulus.fillColor = pos, size, color
            stimulus.draw()
