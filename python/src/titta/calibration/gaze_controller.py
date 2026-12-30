"""What the controllers that follow the participant's gaze have in common."""
import math
from typing import Any, NamedTuple

import numpy as np

from ..checked import Checked
from ..eyes import eye_mask, gaze_pixels
from ..struct import Struct, get
from .controller import Controller
from .overlay import Overlay

nan = math.nan


class GazeFrame(NamedTuple):
    """What a controller bases a decision on, see :meth:`GazeController.advance`."""
    gaze: Any                   # samples of the last moments, as tracker.buffer.peek_n returns them
    time: int                   # current time, in microseconds
    keys: tuple = ()            # names of the keys that are down
    eyes: tuple = (True, True)  # which eyes to use (left, right)
    events: tuple = ()          # PointEvents to receive before deciding
    random: float = 1           # random number from 0 to 1
    order: Any = None           # order in which to validate points, starting at 0


class GazeController(Checked, Controller):
    """Base class of the controllers of Titta, which react to where the participant looks.

    ``display`` shows the points, and should also be ``settings.advcal.draw_function``.
    ``resolution`` is that of the participant's screen in pixels, ``win.size``.
    ``reward_provider`` is optional, see :mod:`titta.reward`. Any of the settings below can be
    given by name, or be assigned later. Durations are in milliseconds.

    A class that is based on this one provides ``_decide``, which returns commands, and
    ``_handle``, which receives events.
    """

    _display_needs = ()         # attributes that this uses of the display
    _stages = 'cal', 'val'      # in which this controller does something

    visible_with_point = False  # Titta shows the points instead, once asked to
    gaze_fetch_dur = 100        # use gaze of this last period
    gaze_method = 'mean'        # 'mean' of this period, or its 'latest' valid sample
    min_valid_gaze_frac = .5    # with a smaller fraction of valid samples, the participant counts as not looking at the screen
    show_gaze_to_operator = True    # draw a cross where the controller thinks that the participant looks

    log_actions = False         # log what the controller does,
    log_events = False          # the events it receives,
    log_rewards = False         # and when the reward changes, which is often
    log_function = staticmethod(print)      # receives the text. Use tracker.send_message to store it with the recording

    def __init__(self, tracker, display, resolution, reward_provider=None, **settings):
        missing = [k for k in self._display_needs if not hasattr(display, k)]
        if missing or isinstance(display, type):
            raise TypeError(f'{display!r} cannot be the display of a {type(self).__name__}. ' + (
                f"It has no {', '.join(missing)}. " if missing else 'Provide an object, not a class. ') + 'See its documentation.')
        self.tracker = tracker
        self.display = display
        self.resolution = resolution
        self.reward_provider = reward_provider
        for name, value in settings.items():
            if name.startswith('_') or not hasattr(type(self), name) or callable(getattr(type(self), name)) and name != 'log_function':
                raise TypeError(f'{type(self).__name__} has no setting {name!r}.')
            setattr(self, name, value)
        self._paces = {}        # those of the settings, which are restored when the controller is switched off
        self._reset()

    @property
    def resolution(self):
        """Width and height of the participant's screen in pixels."""
        return self._resolution

    @resolution.setter
    def resolution(self, resolution):
        resolution = np.array(resolution, float)
        if resolution.shape != (2,):
            raise ValueError('The resolution must be a width and a height.')
        self._resolution = resolution

    def _reset(self):
        """Forget the state, but not the points."""
        self.gaze = self.left_gaze = self.right_gaze = np.full(2, nan)      # in pixels from the center, with y upward
        self.gaze_time = nan            # of the latest sample, in ms
        self.is_on_screen = False
        self._on_screen_since = nan
        self._off_screen_since = nan
        self._on_target_since = nan     # when the current period of looking at the point started,
        self._off_target_since = nan    # or of looking elsewhere
        self.is_active = False          # switched on by the operator
        self.is_rewarding = False
        self._awaiting = None           # what was asked of Titta: 'collect', 'discard', 'compute' or 'clear'
        self._last_event = None         # one that has not been handled yet
        self._point_shown = False       # Titta itself shows a point
        self._new_status = True
        self._frequency = None
        self._overlays = {}

    # ---- called by Titta ----

    def tick(self):
        """See :meth:`titta.Controller.tick`. Gets gaze, decides with :meth:`advance`, and gives the reward."""
        frame = self._read_frame()
        before = self.is_rewarding
        commands, on = self.advance(frame)
        if self.reward_provider is not None:
            if on != before:
                (self.reward_provider.start if on else self.reward_provider.stop)()
            self.reward_provider.tick()
        return commands

    def advance(self, frame):
        """Decide what to do with this :class:`GazeFrame`. Returns the commands, and whether there should be a reward.

        This does not use the eye tracker, clock, keyboard or reward provider. It can thus also
        be called with recorded gaze and events, to see what the controller would have done. Then
        use None for the ``tracker`` when making the controller.
        """
        for event in frame.events:
            self.receive_update(event)
        commands = self._decide(frame)
        return commands, self.is_rewarding

    def receive_update(self, event):
        self._log('event', f'received event: {event.type}')
        text = self._describe_event(event) if event.type.split('_')[0] in self._stages else None
        if text and not event.type.endswith('enter'):
            self._log('event', text)
        self._handle(event)
        if text and event.type.endswith('enter'):
            self._log('event', text)

    def _describe_event(self, event):
        stage, what = event.type.split('_', 1)
        name = _NAMES[stage]
        if what == 'enter':
            return f'{name} mode entered'
        if what == 'cleared':
            return 'calibration clear result received'
        if what in ('collect_done', 'discard'):
            is_ok = stage == 'val' or event.result.status == 0
            return f"{name} point {'collect' if what == 'collect_done' else what}: {'success' if is_ok else 'failed'}"
        if what == 'compute_and_apply':
            return f"calibration compute and apply result received: {'success' if succeeded(event.result) else 'failed'}"
        return None

    def shutdown(self):
        """Stop the reward, and restore the settings."""
        if self.reward_provider is not None:
            self.reward_provider.stop()
        self.is_rewarding = False
        for stage in list(self._paces):
            self._restore_pace(stage)

    # ---- for the classes based on this one ----

    def _read_frame(self):
        tracker = self.tracker
        if self._frequency is None:     # reading it later would wait for the eye tracker to finish an action
            self._frequency = tracker.frequency
        n = max(1, math.floor(self.gaze_fetch_dur * self._frequency / 1000 + .5))
        return GazeFrame(tracker.buffer.peek_n('gaze', n), tracker.buffer.system_timestamp, eyes=eye_mask(tracker.calibration_eye))

    def _update_gaze(self, frame):
        previous = self.gaze_time
        both, left, right, self.gaze_time, self.is_on_screen = latest_gaze(
            frame, self.resolution, self.gaze_method, self.min_valid_gaze_frac, self.gaze_fetch_dur)
        self.gaze, self.left_gaze, self.right_gaze = ((p - self.resolution / 2) * (1, -1) for p in (both, left, right))
        if self.gaze_time - previous > self.gaze_fetch_dur:     # we do not know where the participant looked meanwhile
            self._on_screen_since = self._on_target_since = self._off_target_since = nan
        if self.is_on_screen:
            self._off_screen_since = nan
            if math.isnan(self._on_screen_since):
                self._on_screen_since = self.gaze_time
        else:
            self._on_screen_since = nan
            if math.isnan(self._off_screen_since):
                self._off_screen_since = self.gaze_time

    def _pixels(self, pos):
        """Position in pixels from the center of a position in the settings."""
        x, y = pos
        return (x - .5) * self.resolution[0], (.5 - y) * self.resolution[1]

    def _positions(self, stage, points, positions):
        """The position of each point, by its ID. By default those in the settings."""
        points = list(points)
        if len(set(points)) != len(points):
            raise ValueError('Use each point only once.')
        if positions is None:
            if self.tracker is None:
                raise ValueError('Without a tracker, also provide the positions of the points.')
            known = getattr(self.tracker.settings.advcal, stage).point_pos
            if not all(1 <= p <= len(known) for p in points):
                raise ValueError(f'The settings have {len(known)} points for this, numbered from 1.')
            positions = [known[p - 1] for p in points]
        positions = np.asarray(positions, float).reshape(-1, 2)
        if len(positions) != len(points) or not ((positions >= 0) & (positions <= 1)).all():
            raise ValueError('Provide a position (x, y), from 0 to 1, for each point.')
        return {p: tuple(pos) for p, pos in zip(points, positions.tolist())}

    def _reward(self, on):
        if on != self.is_rewarding:
            self.is_rewarding = on
            self._log('reward', f'reward: {"on" if on else "off"}')
            self._new_status = True

    def _status(self, text):
        self._new_status = False
        return f'{text}\nReward: {"on" if self.is_rewarding else "off"}'

    def _set_pace(self, stage):
        """The controller, not Titta, determines how long a point is shown before collecting data."""
        if self.tracker is not None and stage not in self._paces:
            self._paces[stage] = self._change_pace(stage, 0)
            self._log('action', f'setting Titta pacing duration for {_NAMES[stage]} to 0')

    def _restore_pace(self, stage):
        if stage in self._paces:
            self._change_pace(stage, self._paces.pop(stage))
            self._log('action', f'resetting Titta pacing duration for {_NAMES[stage]}')

    def _change_pace(self, stage, duration):
        settings = self.tracker.get_options()
        group = getattr(settings.advcal, stage)
        previous, group.pace_duration = group.pace_duration, duration
        self.tracker.set_options(settings)
        return previous

    def _overlay(self, win):
        if id(win) not in self._overlays:
            self._overlays[id(win)] = Overlay(win)
        return self._overlays[id(win)]

    def _draw_gaze(self, overlay, scale, *gaze_and_color):
        size = np.array([1 / 40, 1 / 120]) * self.resolution[1]
        for gaze, color in gaze_and_color:
            overlay.cross(gaze * scale, size, color)

    def _log(self, what, text):
        if getattr(self, f'log_{what}s'):
            self.log_function(f'{type(self).__name__}: {text}')


_NAMES = {'cal': 'calibration', 'val': 'validation'}


def latest_gaze(frame, resolution, method, min_fraction, max_age):
    """Mean, left and right gaze in pixels from the top left, the time (ms) for which it holds, and whether it is on the screen.

    That is the time of the last sample, or that of the frame if it is older than ``max_age`` ms.
    """
    time, gaze = frame.time / 1000, frame.gaze
    if gaze is not None and len(gaze) and len(gaze.system_time_stamp):
        latest = int(gaze.system_time_stamp[-1]) / 1000
        if time - latest > max_age:
            gaze = None
        else:
            time = latest
            # Also if the last sample is recent, do not use those from before this period
            recent = gaze.system_time_stamp >= frame.time - int(max_age * 1000)
            if not recent.all():
                gaze = Struct(system_time_stamp=gaze.system_time_stamp, **{eye: Struct(gaze_point=Struct(
                    on_display_area=gaze[eye].gaze_point.on_display_area, valid=np.asarray(gaze[eye].gaze_point.valid, bool) & recent))
                    for eye in ('left', 'right')})
    both, left, right = gaze_pixels(gaze, resolution, frame.eyes, method, min_fraction)
    return both, left, right, time, bool(((both > 0) & (both < resolution)).all())


def distance(a, b):
    """In pixels. NaN if there is no gaze."""
    return math.hypot(a[0] - b[0], a[1] - b[1])


def succeeded(result):
    """Whether computing a calibration worked for at least one eye."""
    calibration = get(result, 'calibration_result')
    return result.status == 0 and calibration is not None and calibration.status.lower().startswith('success')
