"""A controller that trains a participant to look at the screen, and then calibrates and validates."""
import math
import random
from enum import IntEnum

import numpy as np

from ..eyes import get_eyes_to_use
from .gaze_controller import _NAMES, GazeController, distance, nan, succeeded


class State(IntEnum):
    CAL_POSITIONING = 0
    CAL_GAZING = 1
    CAL_CALIBRATING = 2
    CAL_DONE = 3
    VAL_VALIDATING = 12
    VAL_DONE = 13


_RE_ENTRY = {'positioning': State.CAL_POSITIONING, 'gazing': State.CAL_GAZING, 'calibrating': State.CAL_CALIBRATING}


class NonHumanPrimateController(GazeController):
    """Trains looking at the screen, then calibrates and validates with videos and rewards. Made for nonhuman primates.

    1. *Positioning:* rewards looking at the screen, for longer and longer.
    2. *Gazing:* rewards looking at a video in the center, which becomes smaller and smaller.
    3. *Calibrating:* shows the video at each calibration point, and collects data when the participant looks at it.
    4. *Validating*, once the operator changes to validation: the same for the validation points.

    ``display`` is a :class:`VideoDisplay`, or a class of your own that also has the attributes
    ``size`` and ``pos``. See :class:`GazeController` for the other arguments. Provide the points
    with :meth:`set_cal_points` and :meth:`set_val_points`.

    When done, it switches itself off, and keeps rewarding looking at the video in the center.
    Keys can be used to give a reward and to skip the training.

    Please cite `Niehorster, Whitham, Lake, Schapiro, Andolina & Yorzinski (2024)
    <https://doi.org/10.3758/s13428-024-02540-y>`_ when you use this.
    """

    force_reward_button = None      # name of a key that gives a reward as long as it is held down, such as 'j'
    skip_training_button = None     # name of a key to skip to calibrating
    max_off_screen_time = 40 / 60 * 1000    # stop the reward after looking away for this long

    # Positioning
    on_screen_time_thresh_cap = 400         # reward looking at the screen after 1 ms, increasing up to this
    on_screen_time_thresh_inc_rate = .01    # chance of increasing it in each frame, if the participant looks for long enough
    # Gazing
    video_shrink_time = 1000                # the video can shrink after looking for this long
    video_shrink_rate = .01                 # chance of that in each frame
    video_sizes = ((1600, 1600), (1200, 1200), (800, 800), (600, 600), (500, 500), (400, 400), (300, 300))
    # Calibrating
    cal_video_size = (300, 300)
    cal_on_target_time = 500                # collect data after looking at the video for this long
    cal_on_target_dist_fac = 1 / 3          # how close to it gaze must be, as a fraction of the height of the screen
    cal_after_first_collected = False       # compute a calibration after the first point, to make gaze during the others more accurate
    # Validating
    val_video_size = (300, 300)
    val_on_target_time = 500
    val_on_target_dist = 150                # in pixels
    val_randomize_targets = True
    # When the controller is switched off
    cal_show_video_when_done = True
    cal_show_video_when_deactivated = True      # if it was switched off by the operator
    cal_video_size_when_not_active = (600, 600)
    cal_not_active_reward_dist_fac = .5     # reward gaze this close to the center of the video, as a fraction of its width
    cal_not_active_reward_time = 500        # after looking for this long
    val_show_video_when_done = True
    val_show_video_when_deactivated = True
    val_video_size_not_active = (600, 600)
    val_not_active_reward_dist_fac = .5
    val_not_active_reward_time = 500

    re_entry_state = 'calibrating'          # where to start when it is switched on again: 'positioning', 'gazing' or 'calibrating'
    video_rect_color = (255, 0, 0)          # shows the operator where the video is

    _display_needs = 'size', 'pos'

    def __init__(self, tracker, display, resolution, reward_provider=None, **settings):
        self._cal, self._val = {}, {}
        super().__init__(tracker, display, resolution, reward_provider, **settings)

    def __setattr__(self, name, value):
        if name == 're_entry_state' and value not in _RE_ENTRY:
            raise ValueError(f"re_entry_state must be {', '.join(map(repr, _RE_ENTRY))}, not {value!r}.")
        super().__setattr__(name, value)

    def set_cal_points(self, points, positions=None):
        """Which points to calibrate, in this order. Numbers of the points in ``settings.advcal.cal.point_pos``, from 1.

        ``positions`` are only needed if there is no tracker.
        """
        if self._state in (State.CAL_CALIBRATING, State.CAL_DONE) and self.is_active:
            raise RuntimeError('The points cannot be changed while calibrating.')
        self._cal = self._positions('cal', points, positions)

    def set_val_points(self, points, positions=None):
        """Which points to validate, as for calibration. Their order is random with ``val_randomize_targets``."""
        if self._state >= State.VAL_VALIDATING and self.is_active:
            raise RuntimeError('The points cannot be changed while validating.')
        self._val = self._positions('val', points, positions)

    def can_control(self, stage):
        return bool(self._cal if stage == 'cal' else self._val)

    def _reset(self):
        super()._reset()
        self._stage = None
        self._state = State.CAL_POSITIONING
        self._shows_video = False           # while switched off
        self._shows_manual_point = False    # or one that this asked for before it was switched off
        self._forced_reward = False
        self._should_rewind = False
        self._should_clear = False          # there may be calibration data, clear these when switched on
        self._clear_cal_now = self._clear_val_now = self._disable_now = False
        self._activations = {'cal': 0, 'val': 0}
        self._thresh = 1                    # current time (ms) that the participant has to look at the screen
        self._size = 0                      # index in video_sizes
        self._cal_point = self._val_point = 0       # index of the current point
        self._undiscarded = set()           # validation points that may have data
        self._draw_command = 'new'          # 'draw' to go on with the video, None to not show it

    # ---- decide what to do ----

    def _read_frame(self):
        frame = super()._read_frame()
        if self._stage == 'val':
            frame = frame._replace(eyes=tuple(np.logical_and(frame.eyes, get_eyes_to_use(self.tracker))))
        if self.force_reward_button or self.skip_training_button:
            from ..ui.input import keys_down
            frame = frame._replace(keys=keys_down())
        order = None
        if self.val_randomize_targets:
            order = random.sample(range(len(self._val)), len(self._val))
        return frame._replace(random=random.random(), order=order)

    def _decide(self, frame):
        force = self.force_reward_button is not None and self.force_reward_button in frame.keys
        if force != self._forced_reward:
            self._forced_reward = force
            self._reward(force)
        if (not force and self._stage != 'val' and self._state < State.CAL_CALIBRATING
                and self.skip_training_button is not None and self.skip_training_button in frame.keys):
            self._state = State.CAL_CALIBRATING
            if self.is_active:
                self._show_video(self.cal_video_size)
            self._new_status = True
            self._log('action', 'calibrating (skipped forward by key press)')
        if not self.is_active and not self._shows_video and not self._shows_manual_point:
            self._reward(False)
            return []
        self._update_gaze(frame)
        if not self.is_active:
            self._reward_when_not_active()
            return []
        return self._decide_cal(frame) if self._stage == 'cal' else self._decide_val(frame)

    def _update_gaze(self, frame):
        super()._update_gaze(frame)
        if not self.is_on_screen:
            self.gaze = np.full(2, nan)

    def _reward(self, on):
        if on or not self._forced_reward:
            super()._reward(on)

    def _decide_cal(self, frame):
        if self.gaze_time - self._off_screen_since > self.max_off_screen_time:
            self._reward(False)
        if self._disable_now:
            self._disable_now = False
            return [('cal', 'disable_controller')]
        if self._clear_cal_now:
            if self._awaiting != 'clear':
                self._awaiting = 'clear'
                self._log('action', 'calibration state is not clean upon controller activation. Requesting to clear it first')
                return [('cal', 'clear')]
            if self._last_event is not None and self._last_event.type == 'cal_cleared':
                self._clear_cal_now = False
                self._awaiting = self._last_event = None
                self._log('action', 'calibration data cleared, starting controller')
        elif self._state == State.CAL_POSITIONING:
            if self._should_rewind:
                self._thresh = 1
                self._should_rewind = False
                self._draw_command = 'new'
                self._new_status = True
                self._log('action', 'rewinding state: reset looking threshold')
            elif self._thresh < self.on_screen_time_thresh_cap:
                self._train_look_screen(frame)
            else:
                self._state = State.CAL_GAZING
                self._draw_command = 'new'
                self._new_status = True
                self._log('action', 'training to look at video')
        elif self._state == State.CAL_GAZING:
            if self._should_rewind:
                self._size = 0
                self._show_video(self.video_sizes[0])
                self._new_status = True
                if _RE_ENTRY[self.re_entry_state] < State.CAL_GAZING:
                    self._state = State.CAL_POSITIONING
                else:
                    self._should_rewind = False
                self._log('action', 'rewinding state: reset video size')
            elif self._size + 1 < len(self.video_sizes):
                self._train_look_video(frame)
            else:
                self._state = State.CAL_CALIBRATING
                self._show_video(self.cal_video_size)
                self._new_status = True
                self._log('action', 'calibrating')
        elif self._state == State.CAL_CALIBRATING:
            return self._calibrate()
        return []

    def _train_look_screen(self, frame):
        time = self.gaze_time - self._on_screen_since
        if time > self._thresh:
            self._reward(True)
        if time > self._thresh * 2 and frame.random <= self.on_screen_time_thresh_inc_rate:
            self._thresh = min(self._thresh * 2, self.on_screen_time_thresh_cap)
            self._new_status = True
            self._log('action', f'on-screen looking time threshold increased to {self._thresh:g}')

    def _train_look_video(self, frame):
        time = self.gaze_time - self._on_screen_since
        if not time > self._thresh:
            return
        close = distance(self.gaze, (0, 0)) < self.video_sizes[self._size][1] * 2       # the video is in the center
        self._reward(close)
        if close and time > self.video_shrink_time and frame.random <= self.video_shrink_rate:
            self._size += 1
            self._resize(self.video_sizes[self._size])
            self._new_status = True
            self._log('action', 'video size decreased to {}x{}'.format(*self.video_sizes[self._size]))

    def _calibrate(self):
        point, pos = list(self._cal.items())[self._cal_point]
        if self._should_rewind:
            event, self._last_event = self._last_event, None
            commands = []
            if self._awaiting != 'clear':
                self._cal_point = 0
                self._draw_command = 'new'
                self._awaiting = 'clear'
                self._log('action', 'rewinding state: clearing the calibration')
                commands = [('cal', 'clear')]
            elif event is None or event.type != 'cal_cleared':
                return []
            else:
                self._awaiting = None
                if _RE_ENTRY[self.re_entry_state] < State.CAL_CALIBRATING:
                    self._state = State.CAL_GAZING
                    self._log('action', 'calibration cleared, continue state rewind')
                else:
                    self._should_rewind = False
                    self._log('action', 'calibration cleared, restarting collection')
                    self._resize(self.cal_video_size)
            self._new_status = True
            return commands
        if self._awaiting is not None:
            event, self._last_event = self._last_event, None
            if event is None:
                return []
            what = self._awaiting, event.type
            if what == ('collect', 'cal_collect_done'):
                return self._collected(point, pos, event.result.status == 0) if event.point_id == point else []
            if what == ('discard', 'cal_discard'):
                if event.point_id == point:
                    if event.result.status != 0:
                        raise RuntimeError(f'The eye tracker could not discard the data of calibration point {point}.')
                    self._awaiting = None
                    self._log('action', f'successfully discarded calibration point {point}')
                return []
            if what == ('compute', 'cal_compute_and_apply'):
                return self._computed(succeeded(event.result))
            self._log('action', f'unexpected update from Titta during calibration: {event.type}, discarding')
            return []
        if distance(self.gaze, self._pixels(pos)) < self.cal_on_target_dist_fac * self.resolution[1]:
            self._reward(True)
            self._off_target_since = nan
            if math.isnan(self._on_target_since):
                self._on_target_since = self.gaze_time
            if self.gaze_time - self._on_target_since > self.cal_on_target_time:
                self._awaiting = 'collect'
                self._last_event = None     # may be from when the operator collected this point
                self._log('action', f'request calibration of point {_describe(point, pos)}')
                return [('cal', 'collect_point', point, pos)]
        else:
            self._on_target_since = nan
            if math.isnan(self._off_target_since):
                self._off_target_since = self.gaze_time
            if self.gaze_time - self._off_target_since > self.max_off_screen_time:
                self._reward(False)
        return []

    def _collected(self, point, pos, is_ok):
        self._new_status |= is_ok
        first = self._cal_point == 0 and self.cal_after_first_collected
        if not is_ok:
            self._awaiting = 'discard'
            self._draw_command = 'new'
            self._log('action', f'failed to collect calibration point {point}, requesting to discard it')
            return [('cal', 'discard_point', point, pos)]
        if self._cal_point + 1 < len(self._cal) and not first:
            self._next_cal_point()
            self._log('action', f'successfully collected calibration point {point}, continue with collection of point '
                                f'{list(self._cal)[self._cal_point]}')
            return []
        self._awaiting = 'compute'
        self._log('action', 'first calibration point successfully collected, requesting computing and applying calibration '
                            'before continuing collection of other points' if first else
                            'all calibration points successfully collected, requesting computing and applying calibration')
        return [('cal', 'compute_and_apply')]

    def _computed(self, is_ok):
        if not is_ok:
            # Start over. The first point comes last, so that all are discarded when its answer comes
            self._awaiting = 'discard'
            self._cal_point = 0
            self._draw_command = 'new'
            self._log('action', 'calibration failed discarding all points and starting over')
            return [('cal', 'discard_point', p, pos) for p, pos in reversed(self._cal.items())]
        self._new_status = True
        if self._cal_point == 0 and self.cal_after_first_collected and len(self._cal) > 1:
            self._next_cal_point()
            self._log('action', 'calibration successfully applied, continuing calibration. Continue with collection of point '
                                f'{list(self._cal)[self._cal_point]}')
            return []
        self._awaiting = None
        self._reward(False)
        self._state = State.CAL_DONE
        self._draw_command = None
        if self.cal_show_video_when_done:
            self._show_video_when_not_active()
        self._log('action', 'calibration successfully applied, disabling controller')
        return [('cal', 'disable_controller')]

    def _next_cal_point(self):
        self._cal_point += 1
        self._awaiting = None
        self._new_status = True
        self._off_target_since = self._on_target_since = nan
        self._draw_command = 'new'

    def _decide_val(self, frame):
        if self._clear_val_now:
            if self._awaiting != 'discard':
                self._val_point = 0
                if self.val_randomize_targets and frame.order is not None:
                    points = list(self._val.items())
                    if sorted(frame.order) != list(range(len(points))):
                        raise ValueError('The order must have the index of each validation point once.')
                    self._val = dict(points[k] for k in frame.order)
                self._awaiting = 'discard'
                self._log('action', 'clearing validation state to be sure its clean upon controller activation')
                return [('val', 'discard_point', p, pos) for p, pos in reversed(self._val.items())]
            if self._last_event is not None and self._last_event.type == 'val_discard' and not self._undiscarded:
                self._clear_val_now = False
                self._awaiting = self._last_event = None
                self._draw_command = 'new'
                self._new_status = True
                self._log('action', 'validation data cleared, starting controller')
        elif self._state == State.VAL_VALIDATING:
            return self._validate()
        return []

    def _validate(self):
        if self._awaiting is not None and self._last_event is not None:
            event, self._last_event = self._last_event, None
            what, is_current = (self._awaiting, event.type), event.point_id == list(self._val)[self._val_point]
            if what == ('collect', 'val_collect_done'):
                if is_current:
                    self._awaiting = None
                    self._new_status = True
                    self._on_target_since = nan
                    if self._val_point + 1 == len(self._val):
                        self._reward(False)
                        self._state = State.VAL_DONE
                        self._draw_command = None
                        if self.val_show_video_when_done:
                            self._show_video_when_not_active()
                        self._log('action', 'validation finished, disabling controller')
                        return [('val', 'disable_controller')]
                    self._val_point += 1
                    self._draw_command = 'new'
                    self._log('action', f'successfully collected validation point {event.point_id}, continue with collection of point '
                                        f'{list(self._val)[self._val_point]}')
            elif what == ('discard', 'val_discard'):
                if is_current:
                    self._awaiting = None
            else:
                self._log('action', f'unexpected update from Titta during validation: {event.type}, discarding')
        point, pos = list(self._val.items())[self._val_point]
        # Unlike when calibrating, data collection is stopped when the participant looks away
        if self._closest(self._pixels(pos)) < self.val_on_target_dist:
            if math.isnan(self._on_target_since):
                self._on_target_since = self.gaze_time
            if self.gaze_time - self._on_target_since > self.val_on_target_time and self._awaiting is None:
                self._reward(True)
                self._awaiting = 'collect'
                self._last_event = None     # may be from when the operator collected this point
                self._undiscarded.add(point)
                self._log('action', f'request collection of validation data for point {_describe(point, pos)}')
                return [('val', 'collect_point', point, pos)]
        else:
            self._on_target_since = nan
            self._reward(False)
            if self._awaiting == 'collect':
                self._awaiting = 'discard'
                self._log('action', f'request discarding validation point {_describe(point, pos)}')
                return [('val', 'discard_point', point, pos)]
        return []

    def _reward_when_not_active(self):
        """Reward looking at the video in the center, or at a point that the operator shows."""
        dist_fac, time = ((self.cal_not_active_reward_dist_fac, self.cal_not_active_reward_time) if self._stage == 'cal' else
                          (self.val_not_active_reward_dist_fac, self.val_not_active_reward_time))
        if self.display.pos is not None and self._closest(self.display.pos) < self.display.size[0] * dist_fac:
            if math.isnan(self._on_target_since):
                self._on_target_since = self.gaze_time
            if self.gaze_time - self._on_target_since > time:
                self._reward(True)
        else:
            self._on_target_since = nan
            self._reward(False)

    def _closest(self, pos):
        """Distance of the closest eye, or of their mean. NaN if there is no gaze."""
        return np.fmin.reduce([distance(gaze, pos) for gaze in (self.gaze, self.left_gaze, self.right_gaze)])

    # ---- what happened ----

    def _handle(self, event):
        stage, what = event.type.split('_', 1)
        is_cal = stage == 'cal'
        if what == 'activate':
            self._activate(stage)
        elif what == 'deactivate':
            self.is_active = self._disable_now = False
            self._awaiting = None
            self._new_status = True
            # If Titta still shows a point that this asked for, treat that as one of the operator
            self._shows_manual_point = self._point_shown
            self._restore_pace(stage)
            if self.cal_show_video_when_deactivated if is_cal else self.val_show_video_when_deactivated:
                if self._point_shown:
                    self._shows_video = True    # when the point is done
                else:
                    self._show_video_when_not_active()
            self._log('action', f'controller deactivated for {_NAMES[stage]}')
        elif what == 'enter':
            self._stage = stage
            if self.is_active:
                self._restore_pace('val' if is_cal else 'cal')
                self._activate(stage)
            elif self._shows_video:
                self._show_video_when_not_active()
        elif what == 'collect_started':
            self._point_shown = True
            self.display.size = self.cal_video_size if is_cal else self.val_video_size
            self._shows_manual_point = not self.is_active
            self._new_status |= self._shows_manual_point
        elif what in ('collect_done', 'collect_cancelled'):
            self._point_shown = False
            self._new_status |= self._shows_manual_point
            self._shows_manual_point = False
            if self._shows_video:
                self._show_video_when_not_active()
            elif self.is_active and self._draw_command is not None:
                # Go back to where the video was, also if this was a point of the operator
                self._show_video({State.CAL_POSITIONING: self.video_sizes[0], State.CAL_GAZING: self.video_sizes[self._size],
                                  State.CAL_CALIBRATING: self.cal_video_size}.get(self._state, self.val_video_size))
            if what == 'collect_done':
                self._last_event = event
                if is_cal:
                    self._should_clear = True
                elif event.point_id in self._val:
                    self._undiscarded.add(event.point_id)
            elif self.is_active and self._awaiting == 'collect':
                # The operator cancelled it. Try again
                if not is_cal:
                    self._undiscarded.discard(event.point_id)
                self._restart()
        elif what == 'discard':
            self._last_event = event
            if not is_cal:
                self._undiscarded.discard(event.point_id)
        elif what == 'compute_and_apply':
            self._last_event = event
        elif what == 'load':
            self._should_clear = True
            if self.is_active:
                if self._stage == 'val':        # validate the calibration that was loaded
                    self._clear_val_now = True
                    self._restart()
                else:                           # the operator wants to use it
                    self._disable_now = True
        elif what == 'cleared':
            self._last_event = event
            self._should_clear = False
            if self.is_active:
                # If done by the operator, for example by changing the eye, start over
                if self._stage == 'val':
                    self._clear_val_now = True
                    self._restart()
                elif self._state == State.CAL_CALIBRATING and not self._should_rewind and not self._clear_cal_now:
                    self._cal_point = 0
                    self._restart()
                    self._log('action', 'calibration was cleared, starting over')
        elif what == 'finished':
            self.shutdown()
            self._log('action', 'cleanup state')
            self._reset()

    def shutdown(self):
        self._forced_reward = False
        super().shutdown()

    def _activate(self, stage):
        self._activations[stage] += 1
        if stage == 'cal':
            re_entry = _RE_ENTRY[self.re_entry_state]
            if self._activations['cal'] > 1 and self._state >= re_entry:
                self._should_rewind = True
                if self._state > re_entry:
                    self._state = State(min(self._state, State.CAL_DONE) - 1)
            elif self._should_clear or self._point_shown:
                self._clear_cal_now = True
            if self._activations['cal'] == 1 and self._state > State.CAL_DONE:
                self._state = State.CAL_POSITIONING
            if self._state == State.CAL_GAZING:
                self._resize(self.video_sizes[self._size])
            elif self._state == State.CAL_CALIBRATING:
                self._resize(self.cal_video_size)
        else:
            self._clear_val_now = True      # always, in case there are any data
            self._state = State.VAL_VALIDATING
            self._resize(self.val_video_size)
        self.is_active, self._disable_now = True, False
        self._shows_video = self._shows_manual_point = False
        self._restart()
        self._set_pace(stage)
        self._log('action', f'controller activated for {_NAMES[stage]}. Activation #{self._activations[stage]}')

    def _restart(self):
        self._awaiting = self._last_event = None
        self._off_target_since = self._on_target_since = nan
        self._draw_command = 'new'
        self._new_status = True

    # ---- what is shown ----

    def _resize(self, size):
        if not self._point_shown:       # else, it gets its size when the point is done
            self.display.size = size

    def _show_video(self, size):
        self._resize(size)
        self._draw_command = 'new'

    def _show_video_when_not_active(self):
        self._show_video(self.cal_video_size_when_not_active if self._stage == 'cal' else self.val_video_size_not_active)
        self._shows_video = True
        self._off_target_since = self._on_target_since = nan

    def status_text(self, force):
        if not (self._new_status or force):
            return None
        if not self.is_active:
            return self._status('Inactive' + ', showing point manually' * self._shows_manual_point)
        return self._status({
            State.CAL_POSITIONING: f'Positioning {self._thresh:g}/{self.on_screen_time_thresh_cap:g}',
            State.CAL_GAZING: f'Gaze training\nvideo size {self._size + 1}/{len(self.video_sizes)}',
            State.CAL_CALIBRATING: f'Calibrating {self._cal_point + 1}/{len(self._cal)}',
            State.CAL_DONE: 'Calibration done',
            State.VAL_VALIDATING: f'Validating {self._val_point + 1}/{len(self._val)}',
            State.VAL_DONE: 'Validation done'}[self._state])

    def _video_pos(self):
        if self._shows_video or self._state in (State.CAL_POSITIONING, State.CAL_GAZING):
            return 0, 0
        if self._state == State.CAL_CALIBRATING:
            return self._pixels(list(self._cal.values())[self._cal_point])
        if self._state == State.VAL_VALIDATING:
            return self._pixels(list(self._val.values())[self._val_point])
        return None

    def draw(self, win, operator_win, tick, scale):
        if not self.is_active and not self._shows_video and not self._shows_manual_point:
            return
        # While Titta shows a point, it calls the display itself
        pos = self._video_pos()
        if self._draw_command is not None and not self._point_shown and pos is not None:
            if self._draw_command == 'new' and self._state == State.CAL_POSITIONING and not self._shows_video:
                self.display.size = self.video_sizes[0]
            self.display(win, self._draw_command, None, pos, tick, self._stage)
            self._draw_command = 'draw'
        if operator_win is None:
            return
        overlay = self._overlay(operator_win)
        if self.display.pos is not None and (not self.is_active or self._state in (
                State.CAL_GAZING, State.CAL_CALIBRATING, State.VAL_VALIDATING)):
            overlay.rect(np.multiply(self.display.pos, scale), np.multiply(self.display.size, scale), self.video_rect_color, 4)
        if self.show_gaze_to_operator:
            self._draw_gaze(overlay, scale, (self.left_gaze, (255, 0, 0)), (self.right_gaze, (0, 0, 255)), (self.gaze, (0, 0, 0)))


def _describe(point, pos):
    return f'{point} @ ({pos[0]:.3f},{pos[1]:.3f})'
