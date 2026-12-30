"""A controller that calibrates in steps, choosing the point by where the participant looks."""
import math

import numpy as np

from .gaze_controller import GazeController, distance, nan, succeeded

NOTHING, COLLECTING, DISCARDING, COLLECTED = range(4)      # state of a point


class MultiStepController(GazeController):
    """Calibrates a point in the center first, and then further points in one or more steps.

    All points of a step are shown at the same time. Data are collected for the point that the
    participant looks at, or as the gaze position is not yet accurate, in whose direction from
    the center. For participants who cannot follow instructions but like to look at things.

    ``display`` is a :class:`MultiTargetDisplay`, or a class of your own based on it. See
    :class:`GazeController` for the other arguments. Provide the points with
    :meth:`set_cal_points`. This controller does not validate.

    When it is done, it switches itself off. A circle then rewards looking at the center, until
    the operator goes on. Looking at a point that the operator shows is rewarded too.
    """

    max_off_screen_time = 300       # stop the reward after looking away for this long
    cal_margin1 = .12               # step 1: how close to the center gaze must be, as a fraction of the width of the screen
    cal_margin2 = .1                # later steps: how far from the center it must be,
    cal_margin_direction = 22.5     # and how close to the direction of a point, in degrees
    cal_on_target_time = 800        # collect data after looking at a point for this long
    cal_after_each_step = False     # compute a calibration after each step, and not only at the end
    cal_aoi_color = (255, 0, 0)     # shows the operator where to look

    show_reward_target_when_done = True
    non_active_reward_delay = 500   # reward after looking at this target for this long
    reward_target_radius = .15      # as a fraction of the width of the screen
    reward_target_color = (255, 0, 0)

    _stages = ('cal',)
    _display_needs = 'set_points', 'set_active_point', 'hide_point', 'show_point'

    def __init__(self, tracker, display, resolution, reward_provider=None, **settings):
        self._steps, self._pos = [], {}
        super().__init__(tracker, display, resolution, reward_provider, **settings)

    def set_cal_points(self, steps, positions=None):
        """Which points to calibrate in each step, such as ``[[3], [1, 5], [2, 4]]``.

        The numbers are those of the points in ``settings.advcal.cal.point_pos``, from 1. The
        first step must have only one point, in the center of the screen. ``positions`` in the
        same form are only needed if there is no tracker.
        """
        if self.is_active:
            raise RuntimeError('The points cannot be changed while the controller is switched on.')
        steps = [list(step) for step in steps]
        if positions is not None:
            if [len(p) for p in positions] != [len(s) for s in steps]:
                raise ValueError('Each step needs as many positions as points.')
            positions = [tuple(p) for step in positions for p in step]
        pos = self._positions('cal', [p for step in steps for p in step], positions)
        if not steps or not all(steps) or len(steps[0]) != 1 or pos[steps[0][0]] != (.5, .5):
            raise ValueError('The first step must have one point, in the center of the screen, and later steps at least one.')
        self._steps, self._pos = steps, pos
        self._reset_points()

    def can_control(self, stage):
        return stage == 'cal' and bool(self._steps)

    def _reset(self):
        super()._reset()
        self._new_status = False
        self._step = 0                  # index of the current step
        self._is_done = False
        self._gazed_point = None        # the one that the participant looks at
        self._active_point = None       # the one for which data are collected or discarded
        self._manual_point = None       # event of the point that the operator shows
        self._on_manual_point = False
        self._shows_reward_target = False
        self._should_clear = False      # there may be calibration data, clear these when switched on
        self._clear_now = False
        self._disable_now = False
        self._activations = 0
        self._reset_points()

    def _reset_points(self):
        self._states = dict.fromkeys(self._pos, NOTHING)

    # ---- decide what to do ----

    def _decide(self, frame):
        idle = not self.is_active and not self._shows_reward_target and self._manual_point is None
        if not idle:
            self._update_gaze(frame)
        if idle or self.gaze_time - self._off_screen_since > self.max_off_screen_time:
            self._reward(False)
        if idle:
            return []
        if not self.is_active:
            if self._manual_point is not None:
                self._reward(self._on_manual_point)
            else:
                self._reward(self.gaze_time - self._on_target_since > self.non_active_reward_delay)
            return []
        if self._disable_now:
            self._disable_now = False
            self._reward(False)
            return [('cal', 'disable_controller')]
        if self._clear_now:
            if self._awaiting != 'clear':
                self._awaiting = 'clear'
                self._log('action', 'calibration state is not clean upon controller activation. Requesting to clear it first')
                return [('cal', 'clear')]
            if self._last_event is not None and self._last_event.type == 'cal_cleared':
                self._clear_now = self._is_done = False
                self._awaiting = self._last_event = None
                self._start_step(0)
                self._log('action', 'calibration data cleared, starting controller')
            return []
        return self._calibrate()

    def _update_gaze(self, frame):
        """Also find out which point the participant looks at."""
        super()._update_gaze(frame)
        if not self.is_on_screen:
            self._on_target_since = nan
        point, is_on = self._find_target()
        if not is_on:
            self._gazed_point = None
            self.display.set_active_point(None)
            self._on_manual_point = False
            self._on_target_since = nan
            return
        if math.isnan(self._on_target_since) or point is not None and point != self._gazed_point:
            self._on_target_since = self.gaze_time
        if self.is_active:
            if point != self._gazed_point:
                self._gazed_point = point
                self.display.set_active_point(point)
        elif self._manual_point is not None:
            self._on_manual_point = True
            self.display.set_active_point(self._manual_point.point_id)

    def _find_target(self):
        """The point that the participant looks at, None if it is not one of ours, and whether there is one."""
        width = self.resolution[0]
        if not self.is_active:
            if self._manual_point is not None:
                return None, distance(self.gaze, self._manual_point.pos_pix) < self.cal_margin1 * width
            return None, distance(self.gaze, (0, 0)) < self.reward_target_radius * width
        points = [p for p in self._steps[self._step] if self._states[p] < COLLECTED]
        if not points:
            return None, False
        if self._step == 0:
            is_on = distance(self.gaze, self._pixels(self._pos[points[0]])) < self.cal_margin1 * width
            return (points[0], True) if is_on else (None, False)
        # Before there is a good calibration, the direction is more reliable than the distance
        if not distance(self.gaze, (0, 0)) > self.cal_margin2 * width:
            return None, False
        difference = [_direction(self.gaze) - _direction(self._pixels(self._pos[p])) for p in points]
        difference = [abs((d + 180) % 360 - 180) for d in difference]
        smallest = min(difference)
        return (points[difference.index(smallest)], True) if smallest < self.cal_margin_direction else (None, False)

    def _calibrate(self):
        commands = []
        if self._is_done:
            return commands
        point = self._active_point
        if self._awaiting is not None:
            if self._awaiting == 'collect' and self._gazed_point != point and self._states[point] == COLLECTING:
                # Looks away from the point
                commands.append(self._discard(point))
                self._log('action', f'request discarding calibration point {self._describe(point)}')
            event, self._last_event = self._last_event, None
            if event is None:
                return commands
            what = self._awaiting, event.type
            if what == ('collect', 'cal_collect_done'):
                if event.point_id == point:
                    commands += self._collected(point, event.result.status == 0)
            elif what == ('discard', 'cal_discard'):
                if event.point_id == point:
                    if event.result.status != 0:
                        raise RuntimeError(f'The eye tracker could not discard the data of calibration point {point}.')
                    self._states[point] = NOTHING
                    self._awaiting = self._active_point = None
                    self._log('action', f'successfully discarded calibration point {point}')
            elif what == ('compute', 'cal_compute_and_apply'):
                commands += self._computed(succeeded(event.result))
            else:       # for example from before the controller was switched on
                self._log('action', f'unexpected update from Titta during calibration: {event.type}, discarding')
        elif all(self._states[p] == COLLECTED for p in self._steps[self._step]):
            commands += self._finish_step()     # the operator collected the last ones
        elif self._gazed_point is not None:
            self._reward(True)
            if self.gaze_time - self._on_target_since > self.cal_on_target_time:
                self._active_point = point = self._gazed_point
                self._awaiting = 'collect'
                self._last_event = None     # may be from when the operator collected this point
                self._states[point] = COLLECTING
                self._log('action', f'request calibration of point {self._describe(point)}')
                commands.append(('cal', 'collect_point', point, self._pos[point]))
        if self._gazed_point is None:
            self._reward(False)
        return commands

    def _collected(self, point, is_ok):
        if not is_ok:
            self._log('action', f'failed to collect calibration point {point}, requesting to discard it')
            return [self._discard(point)]
        self._states[point] = COLLECTED
        self._active_point = None
        self._new_status = True
        if any(self._states[p] < COLLECTED for p in self._steps[self._step]):
            self._awaiting = None
            self._on_target_since = nan
            self._log('action', f'successfully collected calibration point {point}, '
                                'continue with collection of other point(s) in this step')
            return []
        return self._finish_step()

    def _finish_step(self):
        """All points of this step are collected."""
        self._new_status = True
        self._last_event = None
        if not self.cal_after_each_step and self._step + 1 < len(self._steps):
            self._next_step()
            return []
        self._awaiting = 'compute'
        self._log('action', 'all calibration points successfully collected for this step, '
                            'requesting computing and applying calibration')
        return [('cal', 'compute_and_apply')]

    def _next_step(self):
        self._start_step(self._step + 1)
        for p in self._steps[self._step]:
            if self._states[p] == COLLECTED:    # by the operator
                self.display.hide_point(p)
        self._awaiting = None
        self._on_target_since = nan

    def _computed(self, is_ok):
        if not is_ok:
            # Start over. The first point comes last, so that all are discarded when its answer comes
            points = [p for step in reversed(self._steps) for p in reversed(step)]
            self._reset_points()
            self._start_step(0)
            self._awaiting, self._active_point = 'discard', points[-1]
            self._log('action', 'calibration failed discarding all points and starting over')
            return [('cal', 'discard_point', p, self._pos[p]) for p in points]
        self._awaiting = None
        self._new_status = True
        if self._step + 1 < len(self._steps):
            self._next_step()
            self._log('action', 'calibration successfully applied for this step. Continue with collection of points for next step')
            return []
        self._reward(False)
        self._is_done = True
        self.display.reset()
        if self.show_reward_target_when_done:
            self._show_reward_target()
        self._log('action', 'calibration successfully applied for last step, disabling controller')
        return [('cal', 'disable_controller')]

    def _discard(self, point):
        self._awaiting = 'discard'
        self._states[point] = DISCARDING
        return 'cal', 'discard_point', point, self._pos[point]

    def _start_step(self, step):
        self._step = step
        points = self._steps[step]
        self.display.set_points(points, [self._pixels(self._pos[p]) for p in points])

    def _restart(self):
        self._awaiting = self._last_event = None
        self._active_point = self._gazed_point = None
        self._on_target_since = nan
        self._new_status = True

    def _show_reward_target(self):
        self._shows_reward_target = True
        self._on_target_since = nan

    def _describe(self, point):
        x, y = self._pos[point]
        return f'{point} @ ({x:.3f},{y:.3f})'

    # ---- what happened ----

    def _handle(self, event):
        kind, point = event.type, event.point_id
        if kind == 'cal_activate':
            self._activations += 1
            if self._activations > 1 or self._should_clear or self._manual_point is not None:
                self._clear_now = True
            else:
                self._is_done = False
            self._awaiting = self._last_event = None
            self.is_active, self._disable_now = True, False
            self._shows_reward_target, self._manual_point = False, None
            self._on_target_since = nan
            self._new_status = True
            self._start_step(0)
            self._set_pace('cal')
            self._log('action', f'controller activated for calibration. Activation #{self._activations}')
        elif kind == 'cal_deactivate':
            self.is_active = False
            self._gazed_point = None
            self._new_status = True
            self._restore_pace('cal')
            if self.show_reward_target_when_done:
                self._show_reward_target()
            self._log('action', 'controller deactivated for calibration')
        elif kind == 'cal_collect_started':
            self._point_shown = True
            self._manual_point = None if self.is_active else event
            self._new_status |= not self.is_active
        elif kind in ('cal_collect_done', 'cal_collect_cancelled'):
            self._point_shown = False
            self._new_status |= self._manual_point is not None
            self._manual_point = None
            if kind == 'cal_collect_done':
                self._last_event = event
                self._should_clear = True
                is_ok = event.result.status == 0
                if self.is_active and self._awaiting == 'discard' and point == self._active_point:
                    return      # keep it on the display, and wait until it is discarded
                if point in self._states:
                    self._states[point] = COLLECTED if is_ok else NOTHING
                if is_ok:
                    self.display.hide_point(point)
                return
            self._new_status = True
            self._on_manual_point = False
            if self.is_active and self._awaiting == 'collect' and point == self._active_point:
                # The operator cancelled it. Try again
                self._states[point] = NOTHING
                self._restart()
        elif kind == 'cal_discard':
            self._last_event = event
            if point in self._states:
                self._states[point] = NOTHING
            self.display.show_point(point)      # as it has to be collected again
        elif kind == 'cal_compute_and_apply':
            self._last_event = event
            self._should_clear = True
        elif kind == 'cal_load':
            self._should_clear = True
            if self.is_active:                  # the operator wants to use this calibration
                self._disable_now = True
        elif kind == 'cal_cleared':
            self._last_event = event
            self._reset_points()
            self.display.show_point()
            self._should_clear = False
            if self.is_active and self._awaiting != 'clear' and not self._clear_now:
                # Done by the operator, for example by changing the eye
                self._is_done = False
                self._restart()
                self._start_step(0)
                self._log('action', 'calibration was cleared, starting over')
        elif kind in ('cal_finished', 'val_finished'):
            self.shutdown()
            self._log('action', 'cleanup state')
            self._reset()

    # ---- what is shown ----

    def status_text(self, force):
        if not (self._new_status or force):
            return None
        if self.is_active:
            left = sum(self._states[p] != COLLECTED for p in self._steps[self._step])
            return self._status(f'Calibrating step {self._step + 1} ({left} left)')
        return self._status('Inactive' + ', showing point manually' * (self._manual_point is not None))

    def draw(self, win, operator_win, tick, scale):
        if not self.is_active and not self._shows_reward_target and self._manual_point is None:
            return
        width = self.resolution[0]
        if not self._point_shown:       # else, Titta itself calls the display
            if self.is_active and (self._clear_now or not self._is_done):
                self.display(win, 'draw', None, None, tick, 'cal')
            elif not self.is_active and self._shows_reward_target:
                self._overlay(win).circle((0, 0), self.reward_target_radius * width, self.reward_target_color, 4)
        if operator_win is None:
            return
        overlay = self._overlay(operator_win)
        color, scaled = self.cal_aoi_color, width * scale
        if self.is_active:
            for p in self._steps[self._step]:
                if self._states[p] == COLLECTED:
                    continue
                line = 8 if p == self._gazed_point else 4
                pos = np.multiply(self._pixels(self._pos[p]), scale)
                if self._step == 0:
                    overlay.circle(pos, self.cal_margin1 * scaled, color, line)
                else:
                    overlay.sector(_direction(pos), self.cal_margin_direction, self.cal_margin2 * scaled, color, line)
        elif self._manual_point is not None:
            overlay.circle(np.multiply(self._manual_point.pos_pix, scale), self.cal_margin1 * scaled, color, 4)
        else:
            overlay.circle((0, 0), self.reward_target_radius * scaled, color, 4)
        if self.show_gaze_to_operator:
            self._draw_gaze(overlay, scale, (self.gaze, (0, 0, 0)))


def _direction(pos):
    return math.degrees(math.atan2(pos[1], pos[0]))
