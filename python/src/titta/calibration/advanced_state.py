"""State and rules of the advanced calibration interface. No drawing, no input and no eye tracker.

:class:`AdvancedCalState` has the records of the attempts, the state of the points, the
queues, the snapshots and the outstanding action of the eye tracker, of which there is never
more than one. It decides whether something is allowed. It returns requests for the caller
to carry out in order, until there are none left:

- ``('message', text, time)``: log a message. ``time`` is None for the current time
- ``('notify', which, stage, point, event, result)``: call ``point_notify_function`` of
  ``settings.advcal.<which>``. ``point`` is None if the event is not about a point
- ``('tracker', kind, argument)``: start an action of the eye tracker. ``kind`` is its name in
  the SDK, which is also in ``state.pending.kind`` until the result is passed to
  :meth:`~AdvancedCalState.complete`
- ``('reenter',)``: leave and enter calibration mode, which clears the calibration
- ``('eye', eye)``: change which eye to calibrate. Followed by ``('reenter',)``
- ``('calibrated_eyes', mask)``: the eye tracker now uses a calibration for these eyes
- ``('aggregate',)``: compute the quality of ``validation_data()``, and pass it to
  ``set_validation_quality()``
- ``('sequence_cleanup',)``: there is a gap in the sequence of points that are shown

Attempts and their records are counted from 1, and 0 means that there is none.
"""
import dataclasses
import enum
import types
import warnings
from typing import Any

import numpy as np

from ..errors import TittaError
from ..eyes import snapshot_eyes
from ..quality import latest_validation
from ..struct import Struct, get, has_value
from .records import CONTINUE, EXIT, SKIP, eye_label, new_record, timestamp


class PointStatus(enum.IntEnum):
    FAILED = -1
    NONE = 0
    COLLECTED = 1
    # The others are what is going on, and are not stored
    DISPLAYING = 2
    COLLECTING = 3
    ENQUEUED = 4
    DISCARDING = 5


class CalStatus(enum.IntEnum):
    FAILED = -1
    NONE = 0
    CALIBRATED = 1
    CALIBRATING = 2
    LOADING = 3


FINISH = {'continue': CONTINUE, 'skip': SKIP, 'abort': EXIT}
_REPLACED = object()    # status of a point whose data are no longer those that a calibration was computed from


@dataclasses.dataclass
class Points:
    pos: np.ndarray     # fraction of the screen, points by (x, y)
    pix: np.ndarray     # pixels from the top left
    status: list        # FAILED, NONE or COLLECTED


@dataclasses.dataclass
class ActivePoint:
    point: int
    phase: str = 'displaying'       # or 'collecting'
    is_new: bool = True             # until it has been drawn
    ready_time: int = None          # when data collection could start for the first time (us)
    start_time: int = None          # when it did


@dataclasses.dataclass
class Pending:
    """The outstanding action of the eye tracker, and what it is for, so that the result ends up in the right place."""
    kind: str
    attempt: int
    action: int
    point: int = None
    is_retry: bool = False
    load: Any = None


class AdvancedCalState:
    def __init__(self, cal_points, val_points, resolution, eye, device, auto_calibrate=False, has_auto=(False, False), now=timestamp):
        """``has_auto`` tells whether there is a controller that can do calibration and validation."""
        self.attempts = []              # records of all attempts
        self.k_cal = 0                  # current attempt
        self.cal_action = 0             # last calibration record of the current attempt
        self.val_action = 0             # last validation record of the current attempt
        self.which_cal = 0              # calibration record that the eye tracker uses
        self.snapshots = []             # [attempt, calibration record, records that contributed to it]
        self.stage = 'cal'              # or 'val'
        self.eye = eye
        self.points = {stage: Points(pos, pos * np.asarray(resolution, float), [PointStatus.NONE] * len(pos))
                       for stage, pos in (('cal', np.asarray(cal_points, float)), ('val', np.asarray(val_points, float)))}
        self.collect_queue = []         # points to show
        self.discard_queue = []         # points to discard
        self.active = None              # ActivePoint that is shown
        self.pending = None             # Pending action of the eye tracker
        self.calibration_status = CalStatus.NONE
        self.used_calibration_points = []       # by the current calibration
        self.auto_calibrate = auto_calibrate    # compute the calibration once no more points are queued
        self.controller_active = False
        self.finished = None            # status, once the interface has to be closed
        self._has_auto = dict(zip(('cal', 'val'), has_auto))
        self._now = now
        self._device = device
        self._requests = []
        self._frame_messages = []       # to log with the time of the next flip
        self._deferred = []             # commands of the controller that wait for the eye tracker
        self._status_last_cal = None    # status of the points from which the last calibration was computed, if known
        self._last_compute = None       # last result of a computation
        self._changes = set()
        self._changed('points', 'lines', 'status')

    def start(self, attempts=None, selection=None):
        """Start with a new attempt in calibration mode.

        If ``selection`` (attempt, calibration) is provided, load that calibration of
        ``attempts`` instead, and start in validation mode.
        """
        if selection is None:
            self._new_attempt()
            self._enter_stage('cal')
            return
        self.attempts = list(attempts)
        self.k_cal = int(selection[0])
        self._enter_stage('val')
        # The old validation should not be copied
        self.attempts[self.k_cal - 1] = Struct(self._attempt, val=[])
        self._load('previous_cal', self.k_cal, int(selection[1]))

    @property
    def _attempt(self):
        return self.attempts[self.k_cal - 1]

    # ---- actions ----

    def refusal(self, action, point=None):
        """Why something cannot be done now: ``'busy'`` if it can become possible later, or ``'invalid'``. None if it can.

        Used both for drawing the interface and for carrying out the action. Actions are

        - ``collect``, ``discard``: a point
        - ``cancel_collect``: of all points
        - ``compute``, ``clear``, ``save_snapshot``
        - ``change_eye``: with ``eye``
        - ``load``: with ``row``, the index in ``snapshots``
        - ``toggle_stage``, ``toggle_controller``, ``toggle_auto_calibrate``, ``plot``
        - ``continue``, ``skip``, ``abort``
        """
        phase = self.phase
        idle = phase == 'idle' and not self.has_queue()
        reason = 'busy'
        if action in ('collect', 'discard'):
            allowed = phase != 'loading'
            if allowed and action == 'collect' and point is not None and self.display_status()[point - 1] in (
                    PointStatus.DISPLAYING, PointStatus.COLLECTING, PointStatus.ENQUEUED):
                allowed, reason = False, 'invalid'
        elif action == 'compute':
            allowed = idle
            # Computing again without changes would give the same calibration
            if self.stage != 'cal' or allowed and self.points['cal'].status == self._status_last_cal:
                allowed, reason = False, 'invalid'
        elif action in ('clear', 'change_eye', 'load', 'save_snapshot', 'continue'):
            allowed = phase in ('idle', 'displaying')
            if action == 'clear' and self.stage != 'cal':
                allowed, reason = False, 'invalid'
        elif action == 'toggle_stage':
            allowed = idle
        elif action == 'plot':
            allowed = idle and self.stage == 'val' and not self.controller_active
        elif action == 'toggle_controller':
            allowed = self._has_auto[self.stage]
        elif action in ('cancel_collect', 'toggle_auto_calibrate', 'skip', 'abort'):
            allowed = True
        else:
            raise ValueError(f'Unknown action {action!r}.')
        return None if allowed and self.finished is None else reason

    def can(self, action, point=None):
        return self.refusal(action, point) is None

    def perform(self, action, point=None, eye=None, row=None):
        """Do something for the operator, if that is possible now. Returns whether it was. See :meth:`refusal`."""
        if not self.can(action, point):
            return False
        if action == 'collect':
            self.collect_queue.append(point)
            self._changed('points')
        elif action == 'discard':
            self._discard(point)
        elif action == 'cancel_collect':
            # Also the point that is shown, if its data are not being collected yet
            if self.collect_queue:
                self._changed('points')
            self.collect_queue = []
            self._cancel_display()
        elif action == 'compute':
            self._compute()
        elif action == 'clear':
            self._drop_work()
            self._clear_calibration()
        elif action == 'change_eye':
            self._drop_work()
            self._change_eye(eye)
            self._new_attempt()
            self._notify('cal', None, 'cal_cleared')
        elif action == 'load':
            self._drop_work()
            self._load('snapshot', *self.snapshots[row][:2], row)
        elif action == 'save_snapshot':
            self._save_snapshot()
        elif action == 'toggle_stage':
            self._enter_stage('val' if self.stage == 'cal' else 'cal')
        elif action == 'toggle_controller':
            self._toggle_controller(self.stage, self.stage)
        elif action == 'toggle_auto_calibrate':
            self.auto_calibrate = not self.auto_calibrate
        elif action in FINISH:
            self._drop_work()
            if self.phase == 'collecting' and self.stage == 'val':
                self._cancel_active()   # no need to wait for this, but do wait for the eye tracker
            self.finished = FINISH[action]
        return True

    def run_commands(self, commands):
        """Carry out commands of a controller, see :class:`titta.calibration.controller.Controller`.

        A controller sends a command once, and then waits for the event that answers it. So
        keep commands that are not possible yet, and try again later. Commands for the other
        stage are ignored.
        """
        todo = self._deferred + [c for c in commands if c[0] == self.stage]
        self._deferred = []
        left = []
        for command in todo:
            if command[0] != self.stage:
                continue    # an earlier command changed the stage
            if left or not self._run_command(command):
                left.append(command)    # stay in order
        self._deferred = left

    def _run_command(self, command):
        """Returns False if the command should be tried again later."""
        name = command[1]
        if name in ('collect_point', 'discard_point'):
            point, pos = command[2:]
            known = self.points[self.stage].pos
            if not 1 <= point <= len(known):
                raise ValueError(f'The controller sent the unknown point {point}. Only points 1 to {len(known)} are known.')
            if not np.allclose(known[point - 1], pos, rtol=0, atol=1e-9):
                raise ValueError(f'The controller sent another position for point {point} than in the settings: '
                                 f'{tuple(pos)}, not {tuple(known[point - 1].tolist())}.')
        if name == 'collect_point':
            return self._try('collect', point)      # if it is being shown already, that is fine
        if name == 'discard_point':
            if not self.can('discard'):
                return False
            self._discard_for_controller(point)
            return True
        if name == 'compute_and_apply':
            unchanged = self.refusal('compute') == 'invalid'
            done = self._try('compute')
            if unchanged and self.stage == 'cal' and self._last_compute is not None:
                # No changes since the last calibration, so its result still counts
                self._notify('cal', None, 'cal_compute_and_apply', self._last_compute)
            return done
        if name == 'clear':
            return self._try('clear')
        if name == 'disable_controller':
            if self.controller_active:
                self._toggle_controller(self.stage, self.stage)
            return True
        raise ValueError(f'Unknown command {name!r} of the controller.')

    def _try(self, action, point=None):
        reason = self.refusal(action, point)
        if reason is None:
            self.perform(action, point)
        return reason != 'busy'

    # ---- progress of points and of the eye tracker ----

    def start_next(self):
        """Start the next queued discard or collection, if nothing is going on."""
        if self.finished is not None:
            return
        while self.discard_queue and self.phase == 'idle':
            point = self.discard_queue.pop(0)
            self._message('DISCARDING', point)
            if self.stage == 'cal':
                self._add_record(point)
                self._request('DiscardData', self._pos(point), point)
            else:
                self._discard_validation(point)     # done right away
            self._changed('points')
        if self.collect_queue and self.phase == 'idle':
            point = self.collect_queue.pop(0)
            self.active = ActivePoint(point)
            self._frame_messages.append(f'POINT ON {self._describe(point)})')
            self._add_record(point)
            self._notify(self.stage, point, f'{self.stage}_collect_started')
            self._changed('points')

    def point_drawn(self, is_ready, flip_time):
        """The active point was shown at this time. ``is_ready`` tells whether data collection may start."""
        self.active.is_new = False
        if is_ready and self.active.ready_time is None:
            self.active.ready_time = flip_time
            self._requests.append(('message', f'POINT READY {self._describe(self.active.point)})', flip_time))

    def begin_sampling(self, time):
        """Start to collect data for the active point, as it has been shown long enough."""
        point = self.active.point
        self.active.phase = 'collecting'
        self.active.start_time = time
        if self.stage == 'cal':
            self._request('CollectData', self._pos(point), point)
            # This removes the data that the eye tracker has for this point
            self.points['cal'].status[point - 1] = PointStatus.NONE
            last = self._status_last_cal
            if last is not None:
                # If the last calibration used data that are now gone, a new one can be
                # computed, also if this point is discarded next
                last[point - 1] = PointStatus.NONE if last[point - 1] in (PointStatus.NONE, PointStatus.FAILED) else _REPLACED
        self._message('COLLECTING', point)
        self._changed('points')

    def complete(self, result, extra=None):
        """Process the result of the outstanding action of the eye tracker.

        ``extra`` is the calibration result to store for ``Compute``, and the mask of the
        calibrated eyes for ``GetCalibrationData``.
        """
        p, action = self.pending, result.work_item.action
        if p is None or p.kind != action:
            raise TittaError(f'Unexpected result {action} of the eye tracker.')
        self.pending = None
        if action == 'CollectData':
            self._collect_done(p, result)
        elif action == 'DiscardData':
            self._discard_done(p, result)
        elif action == 'Compute':
            self._compute_done(p, result, extra)
        elif action == 'GetCalibrationData':
            record = self.attempts[p.attempt - 1].cal[p.action - 1]
            record.computed_cal, record.calibrated_eyes = result.calibration_data, extra
            self._changed('points')
        elif action == 'ApplyCalibrationData':
            self._load_done(p.load, result)

    def complete_validation(self, gaze):
        """Gaze for the active validation point has been collected."""
        point, record = self.active.point, self._attempt.val[self.val_action - 1]
        record.gaze_data = gaze
        self.points['val'].status[point - 1] = PointStatus.COLLECTED
        self._message('COLLECTED', point)
        self._frame_messages.append(f'POINT OFF {self._describe(point)})')
        self._notify('val', point, 'val_collect_done', record)
        self._requests.append(('aggregate',))
        self._point_done()

    def set_validation_quality(self, all_points):
        """Store the quality computed from :meth:`validation_data` with the last validation record."""
        for record in reversed(self._attempt.val[:self.val_action]):
            if record.which_cal == self.which_cal and not record.was_cancelled and not record.was_discarded and (
                    np.isnan(record.point[0]) or has_value(record, 'gaze_data')):
                record.all_points = all_points
                break
        self._changed('lines', 'points')    # the quality of a point may have changed too

    # ---- queries ----

    def take_requests(self):
        requests, self._requests = self._requests, []
        return requests

    def take_frame_messages(self):
        messages, self._frame_messages = self._frame_messages, []
        return messages

    def take_changes(self):
        """What changed since the last time: ``'points'``, ``'lines'`` or ``'status'``."""
        changes, self._changes = self._changes, set()
        return changes

    def has_changes(self):
        return bool(self._changes)

    def has_queue(self):
        return bool(self.collect_queue or self.discard_queue)

    @property
    def phase(self):
        """What is going on.

        - ``'idle'``: nothing, but points may be queued
        - ``'displaying'``: a point is shown, but its data are not collected yet
        - ``'collecting'``: collecting or discarding data of a point
        - ``'computing'``: computing a calibration, or getting its data
        - ``'loading'``: loading a calibration
        """
        if self.pending is not None:
            return {'CollectData': 'collecting', 'DiscardData': 'collecting', 'Compute': 'computing',
                    'GetCalibrationData': 'computing', 'ApplyCalibrationData': 'loading'}[self.pending.kind]
        return 'idle' if self.active is None else self.active.phase

    def display_status(self):
        """Status of each point of the current stage. What is going on with a point goes before its lasting status."""
        status = list(self.points[self.stage].status)
        if self.pending is not None and self.pending.kind == 'DiscardData':
            status[self.pending.point - 1] = PointStatus.DISCARDING
        for point in self.collect_queue:
            status[point - 1] = PointStatus.ENQUEUED
        if self.active is not None:
            status[self.active.point - 1] = PointStatus[self.active.phase.upper()]
        return status

    def validation_data(self):
        """Gaze data of the points that were validated for the current calibration, or None.

        ``point_pos`` has a row for each point: id, x and y in pixels, and x and y as fraction of the screen.
        """
        vals = self._attempt.val
        records = sorted((vals[k - 1] for k in current_validations(self._attempt, self.which_cal)), key=lambda r: r.point[0])
        if not records:
            return None
        return Struct(gaze_data=[r.gaze_data for r in records], point_pos=np.array([r.point for r in records]))

    def validation(self, attempt=None, which_cal=None):
        """Quality of the last validation of a calibration, and the record that has it. Or (None, None).

        By default that of the current calibration. Otherwise provide the numbers of the attempt and calibration.
        """
        if attempt is None:
            attempt, which_cal = self.k_cal, self.which_cal
        vals = self.attempts[attempt - 1].val
        if self.active is not None and self.stage == 'val' and attempt == self.k_cal:
            vals = vals[:self.val_action - 1]       # the last one is in progress and does not have data yet
        number, all_points = latest_validation(Struct(val=vals), which_cal)
        return (None, None) if number is None else (all_points, vals[number - 1])

    def current_snapshot(self):
        """Index of the snapshot of the current calibration, or None."""
        return next((k for k, s in enumerate(self.snapshots) if s[:2] == [self.k_cal, self.which_cal]), None)

    # ---- resets ----

    def _new_attempt(self):
        """Start with a clean slate. The eye tracker may not be busy, and may not have a calibration."""
        if self.pending is not None or self.active is not None:
            raise RuntimeError('Cannot start a new attempt while busy.')
        record = new_record('advanced_attempt')
        record.timestamp, record.device, record.eye = self._now(), self._device, self.eye
        self.attempts.append(record)
        self.k_cal = len(self.attempts)
        self.cal_action = self.val_action = self.which_cal = 0
        self.collect_queue, self.discard_queue, self._deferred = [], [], []
        for points in self.points.values():
            points.status = [PointStatus.NONE] * len(points.pos)
        self.calibration_status = CalStatus.NONE
        self.used_calibration_points = []
        self._status_last_cal = self._last_compute = None
        self._changed('points', 'lines', 'status')

    def _drop_work(self):
        """Forget about all queued points, and stop showing a point."""
        self.collect_queue, self.discard_queue, self._deferred = [], [], []
        self._cancel_display()

    def _clear_calibration(self):
        self._requests.append(('reenter',))
        self._new_attempt()
        self._notify('cal', None, 'cal_cleared')

    def _change_eye(self, eye):
        self.eye = eye
        self._requests += [('eye', eye), ('reenter',)]

    # ---- stage and controller ----

    def _enter_stage(self, stage):
        old = 'val' if self.stage == stage else self.stage      # the same at the start
        self.stage = stage
        self._deferred = []
        name = {'cal': 'CALIBRATION', 'val': 'VALIDATION'}[stage]
        self._requests.append(('message', f'ENTER {name} MODE ({eye_label(self.eye)}), calibration no. {self.k_cal}', None))
        if self.controller_active and not self._has_auto[stage]:
            self._toggle_controller(old, stage)
        self._requests.append(('notify', old, stage, None, f'{stage}_enter', None))
        self._changed('points', 'lines', 'status')

    def _toggle_controller(self, which, stage):
        self.controller_active = not self.controller_active
        self._deferred = []
        event = f'{which}_{"activate" if self.controller_active else "deactivate"}'
        self._requests.append(('notify', which, stage, None, event, None))
        self._changed('points')

    # ---- discarding and cancelling ----

    def _discard(self, point):
        """The first discard of a point that is queued or shown again only cancels that. Its data are kept."""
        if point in self.collect_queue:
            self.collect_queue = [p for p in self.collect_queue if p != point]
            self._changed('points')
        elif self._is_active(point):
            if self.active.phase == 'displaying':
                self._cancel_display()
            else:
                self._discard_data(point)
        elif self._status(point) == PointStatus.COLLECTED:
            self._discard_data(point)

    def _discard_for_controller(self, point):
        """A controller expects that the point has no data afterward, so cancel and discard.

        It waits for the event of the discard, so that is also sent if there is nothing to discard.
        """
        is_discarding = self.pending is not None and self.pending.kind == 'DiscardData' and self.pending.point == point
        if point in self.collect_queue or self._is_active(point) and self.active.phase == 'displaying':
            self._discard(point)
        if self._is_active(point) or self._status(point) == PointStatus.COLLECTED:
            if not is_discarding:
                self._discard_data(point)
        elif not is_discarding:
            self._notify(self.stage, point, f'{self.stage}_discard', Struct(status=0) if self.stage == 'cal' else None)

    def _discard_data(self, point):
        if point not in self.discard_queue:
            self.discard_queue.append(point)
        if self.stage == 'val' and self._is_active(point):
            # This can stop right away. For calibration, the eye tracker first has to be done collecting
            self._cancel_active()
        self._changed('points')

    def _cancel_display(self):
        """Stop showing a point, if its data are not being collected yet."""
        if self.active is not None and self.active.phase == 'displaying':
            self._cancel_active()

    def _cancel_active(self):
        point = self.active.point
        self._frame_messages.append(f'POINT OFF {self._describe(point)}), cancelled')
        number = self.cal_action if self.stage == 'cal' else self.val_action
        self._attempt[self.stage][number - 1].was_cancelled = True
        self.active = None
        self._notify(self.stage, point, f'{self.stage}_collect_cancelled')
        if not self.controller_active:
            self._requests.append(('sequence_cleanup',))
        self._changed('points')

    def _discard_validation(self, point):
        # Mark all measurements of this point for the current calibration, so that no older one is used instead
        for record in self._attempt.val[:self.val_action]:
            if record.point[0] == point and record.which_cal == self.which_cal and not record.was_cancelled:
                record.was_discarded = True
        self.points['val'].status[point - 1] = PointStatus.NONE
        self._message('DISCARDED', point)
        self._notify('val', point, 'val_discard')
        self._add_record(None)      # this gets the quality of the remaining points
        self._requests.append(('aggregate',))
        self._changed('lines')

    # ---- actions of the eye tracker ----

    def _request(self, kind, argument=None, point=None):
        if self.pending is not None:
            raise RuntimeError('The eye tracker is busy.')
        self.pending = Pending(kind, self.k_cal, self.cal_action, point)
        self._requests.append(('tracker', kind, argument))

    def _collect_done(self, p, result):
        if result.status == 0:
            self.points['cal'].status[p.point - 1] = PointStatus.COLLECTED
            self._message('COLLECTED', p.point)
            status = 'ok'
        else:
            self._message('FAILED', p.point)
            if not p.is_retry and self.finished is None:
                # Immediately try once more
                self._request('CollectData', self._pos(p.point), p.point)
                self.pending.is_retry = True
                self._message('COLLECTING', p.point)
                return
            self.points['cal'].status[p.point - 1] = PointStatus.FAILED
            status = f'failed ({result.status_string})'
        self.attempts[p.attempt - 1].cal[p.action - 1].collect_status = result
        self._frame_messages.append(f'POINT OFF {self._describe(p.point)}), status: {status}')
        self._notify('cal', p.point, 'cal_collect_done', result)
        self._point_done()
        self._compute_automatically()

    def _point_done(self):
        self.active = None
        if not self.collect_queue and not self.controller_active:
            self._requests.append(('sequence_cleanup',))
        self._changed('points')

    def _discard_done(self, p, result):
        self.points['cal'].status[p.point - 1] = PointStatus.NONE
        records = self.attempts[p.attempt - 1].cal
        records[p.action - 1].discard_status = result
        self._message('DISCARDED', p.point)
        # Find the data that were discarded
        for record in reversed(records):
            if record.point[0] == p.point and not (record.was_cancelled or record.was_discarded or has_value(record, 'discard_status')):
                record.was_discarded = True
                break
        self._notify('cal', p.point, 'cal_discard', result)
        self._changed('points')
        self._compute_automatically()

    def _compute_automatically(self):
        if self.auto_calibrate and not self.controller_active and self.can('compute'):
            self._compute()

    def _compute(self):
        self._status_last_cal = list(self.points['cal'].status)
        if all(s == PointStatus.NONE for s in self._status_last_cal):
            # Without points, the operator wants to clear the calibration
            self._clear_calibration()
        else:
            self.calibration_status = CalStatus.CALIBRATING
            self._request('Compute')
            self._changed('status')

    def _compute_done(self, p, result, cal_result):
        self.attempts[p.attempt - 1].cal[p.action - 1].compute_result = cal_result
        self._last_compute = result
        label = f'({eye_label(self.eye)}), calibration no. {p.attempt}'
        if not cal_result.status.lower().startswith('success'):     # also 'successLeftEye'
            self.calibration_status = CalStatus.FAILED
            self._requests.append(('message', f'CALIBRATION FAILED {label}', None))
        else:
            self.calibration_status = CalStatus.CALIBRATED
            if len(cal_result.points):
                self.which_cal = p.action
            # Until its data are there, the calibration cannot be used for a snapshot
            self._request('GetCalibrationData')
            # Validation starts again
            points = self.points['cal']
            self.points['val'].status = [PointStatus.NONE] * len(self.points['val'].pos)
            # The eye tracker may not have used the data of some points
            self.used_calibration_points = point_ids(points.pos, cal_result.points)
            points.status = [s if k in self.used_calibration_points else PointStatus.NONE for k, s in enumerate(points.status, 1)]
            self._requests.append(('message', f'CALIBRATION SUCCEEDED {label}, points {self._used()}', None))
        self._changed('points', 'lines', 'status')
        self._notify('cal', None, 'cal_compute_and_apply', result)

    # ---- snapshots ----

    def _save_snapshot(self):
        if self.current_snapshot() is None:
            self.snapshots.append([self.k_cal, self.which_cal, contributing_records(self._attempt, self.which_cal)])

    def _load(self, source, attempt, which_cal, row=None):
        """Load a calibration.

        ``source`` is ``'snapshot'`` (``row`` is its index), ``'previous_cal'`` or, to get
        back the calibration after a failed load, ``'restore'``.
        """
        record = self.attempts[attempt - 1]
        load = types.SimpleNamespace(
            source=source, attempt=attempt, which_cal=which_cal, row=row, eye=record.eye,
            cals=self.snapshots[row][2] if source == 'snapshot' else contributing_records(record, which_cal),
            # What there is now, in case loading fails
            prior_eye=self.eye, prior_status=self.calibration_status, did_switch_eye=record.eye != self.eye)
        if load.did_switch_eye:
            self._change_eye(load.eye)
        if which_cal == 0:
            # There are no data to load. Clear the calibration instead
            if not load.did_switch_eye:
                self._requests.append(('reenter',))
            self._use_loaded(load)
            self._notify('cal', None, 'cal_cleared')
        else:
            if not load.cals or not has_value(load.cals[-1], 'computed_cal'):
                raise TittaError('There are no saved calibration data to load.')
            self._request('ApplyCalibrationData', load.cals[-1].computed_cal)
            self.pending.load = load
            self.calibration_status = CalStatus.LOADING
        self._changed('points', 'lines', 'status')

    def _load_done(self, load, result):
        self._changed('points', 'lines', 'status')
        if result.status != 0:
            self._load_failed(load, result)
            return
        self._requests.append(('calibrated_eyes', snapshot_eyes(load.cals[-1])))
        if load.source == 'restore':
            # Back to where it was, except that data of points that were not part of this calibration are lost
            self._set_used_points(load.cals[-1])
        else:
            self._use_loaded(load)
        self.calibration_status = CalStatus.CALIBRATED
        what = 'RESTORED' if load.source == 'restore' else 'LOADED'
        which = f'attempt {load.attempt}, cal {load.which_cal}'
        self._requests.append(('message', f'CALIBRATION {what} ({eye_label(self.eye)}), {which}', None))
        if load.source == 'previous_cal':
            self._save_snapshot()
        self._notify('cal', None, 'cal_load', result)

    def _load_failed(self, load, result):
        if load.source == 'previous_cal':
            raise TittaError(f'Could not load the previous calibration: {result.status_string}')
        warnings.warn(f'Could not load calibration: {result.status_string}')
        self._requests.append(('message', f'CALIBRATION LOAD FAILED: {result.status_string}', None))
        if load.source != 'restore' and not load.did_switch_eye:
            # The eye tracker still has the previous calibration
            self.calibration_status = load.prior_status
            return
        if load.source != 'restore':
            # The previous calibration was lost when changing the eye
            self._change_eye(load.prior_eye)
            if self.which_cal:
                self._load('restore', self.k_cal, self.which_cal)
                return
        self._new_attempt()
        self._notify('cal', None, 'cal_cleared')

    def _use_loaded(self, load):
        """Make a new attempt from what was loaded."""
        old = self.attempts[load.attempt - 1]
        attempt = new_record('advanced_attempt')
        attempt.timestamp, attempt.device, attempt.eye = self._now(), self._device, load.eye
        # Copies, as records can change later. Quality is computed again below, for the last one
        attempt.cal = [Struct(r) for r in load.cals]
        attempt.val = [Struct(old.val[k - 1], which_cal=len(attempt.cal), all_points=None)
                       for k in current_validations(old, load.which_cal)]
        attempt.loaded_from = Struct(source={'previous_cal': 'previousCal'}.get(load.source, load.source),
                                     which_attempt=load.attempt, which_cal=load.which_cal, timestamp=old.timestamp)
        self._new_attempt()
        if load.source == 'previous_cal':
            self.attempts, self.k_cal = [None], 1       # only keep the one that was loaded
        self.attempts[self.k_cal - 1] = attempt
        self.cal_action = self.which_cal = len(attempt.cal)
        self.val_action = len(attempt.val)
        if self.cal_action:
            self._set_used_points(attempt.cal[-1])
        self._requests.append(('message', f'LOAD CALIBRATION ({eye_label(load.eye)}), attempt {load.attempt}, cal {load.which_cal}, '
                               f'points {self._used()}', None))
        for record in attempt.val:
            self.points['val'].status[int(record.point[0]) - 1] = PointStatus.COLLECTED
        if attempt.val:
            self._requests.append(('aggregate',))
        if load.source == 'snapshot':
            self.snapshots[load.row][:2] = self.k_cal, self.cal_action      # it is now also the current one

    def _set_used_points(self, record):
        points = self.points['cal']
        self.used_calibration_points = point_ids(points.pos, record.compute_result.points)
        points.status = [PointStatus.COLLECTED if k in self.used_calibration_points else PointStatus.NONE
                         for k in range(1, len(points.pos) + 1)]
        self._status_last_cal = self._last_compute = None

    # ---- helpers ----

    def _changed(self, *what):
        self._changes.update(what)

    def _is_active(self, point):
        return self.active is not None and self.active.point == point

    def _status(self, point):
        return self.points[self.stage].status[point - 1]

    def _pos(self, point):
        return self.points[self.stage].pos[point - 1]

    def _add_record(self, point):
        """Add a record for something that is done in the current stage. For validation, ``point`` can be None."""
        record = new_record(f'advanced_{self.stage}')
        if point is not None:
            p = self.points[self.stage]
            record.point = np.array([point, *p.pix[point - 1], *p.pos[point - 1]])
        record.timestamp = self._now()
        if self.stage == 'cal':
            self.cal_action += 1
        else:
            record.which_cal = self.which_cal
            self.val_action += 1
        self._attempt[self.stage].append(record)

    def _describe(self, point):
        x, y = self.points[self.stage].pix[point - 1]
        return f'{point} ({x:.0f} {y:.0f}'

    def _message(self, what, point):
        x, y = self._pos(point)
        self._requests.append(('message', f'POINT {what} {self._describe(point)}, in tracker space: {x:.3f} {y:.3f})', None))

    def _notify(self, which, point, event, result=None):
        self._requests.append(('notify', which, self.stage, point, event, result))

    def _used(self):
        return f'[{" ".join(map(str, sorted(self.used_calibration_points)))}]'


def point_ids(positions, result_points):
    """Which of the calibration points those in a result of the eye tracker are, counted from 1."""
    ids = []
    for p in result_points:
        pos = np.ravel(p.position)
        same = np.flatnonzero((np.abs(positions - pos) < .0001).all(1))
        if len(same) != 1:
            raise TittaError(f'The eye tracker returned a calibration point that is not unique or not known: {pos.tolist()}')
        ids.append(int(same[0]) + 1)
    return ids


def contributing_records(attempt, which_cal):
    """Copies of the records that contributed to a calibration, in chronological order. The last one has the calibration itself.

    Data that were discarded after the calibration was computed did contribute to it.
    """
    out, points = [], set()
    # The last successful action for each point
    for record in reversed(attempt.cal[:which_cal]):
        point = record.point[0]
        if np.isnan(point) or point in points or record.was_cancelled:
            continue
        is_discard = has_value(record, 'discard_status')
        if is_discard or has_value(record, 'collect_status') and record.collect_status.status == 0:
            points.add(point)       # if this is a discard, its older data did not contribute
            if is_discard and record.discard_status.status != 0:
                continue
            copy = new_record('advanced_cal')
            for name in ('point', 'timestamp', 'collect_status', 'discard_status'):
                copy[name] = get(record, name, copy[name])
            out.insert(0, copy)
    if out:
        cal = attempt.cal[which_cal - 1]
        out[-1].compute_result, out[-1].computed_cal, out[-1].calibrated_eyes = cal.compute_result, cal.computed_cal, snapshot_eyes(cal)
    return out


def current_validations(attempt, which_cal):
    """Numbers of the records with the current data of each point for a calibration, in chronological order.

    A point whose last measurement was discarded has no data. Older measurements of it are not used again.
    """
    out, points = [], set()
    vals = get(attempt, 'val') or []
    for k in range(len(vals), 0, -1):
        record = vals[k - 1]
        if not record or np.isnan(record.point[0]) or record.which_cal != which_cal or record.was_cancelled or record.point[0] in points:
            continue
        if record.was_discarded or has_value(record, 'gaze_data'):
            points.add(record.point[0])
            if not record.was_discarded:
                out.insert(0, k)
    return out
