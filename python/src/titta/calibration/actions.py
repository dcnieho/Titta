"""Calibration actions of the eye tracker, and restoring its state."""
import contextlib
import math
import time as _time
import types
import warnings

import numpy as np

from ..errors import CalibrationAborted, TittaError
from ..eyes import eye_mask, snapshot_eyes
from ..struct import Struct, get
from .records import eye_label

STREAMS = ('gaze', 'eye_openness', 'eye_image', 'external_signal', 'time_sync', 'positioning')


class Actions:
    """Actions are asynchronous: start one, and then :meth:`poll` or :meth:`wait` for its result.

    ``cancelled`` is a function that returns whether the operator wants to stop waiting. It
    is called repeatedly, and should only react to key presses since the previous call.
    """

    def __init__(self, tracker, cancelled=lambda: False):
        self._tracker = tracker
        self._cancelled = cancelled
        self._pending = []          # results that arrived while waiting for that of another action
        self._started = 0

    @property
    def _buffer(self):
        return self._tracker.buffer

    def _eye(self):
        eye = self._tracker.calibration_eye
        return None if eye == 'both' else eye

    # ---- starting actions ----

    def _start(self):
        self._started = _time.perf_counter()    # the timeout is per action

    def collect(self, pos):
        self._start()
        self._buffer.calibration_collect_data(pos, self._eye())

    def compute(self):
        self._start()
        self._buffer.calibration_compute_and_apply()

    def get_data(self):
        self._start()
        self._buffer.calibration_get_data()

    def discard(self, pos):
        self._start()
        self._buffer.calibration_discard_data(pos, self._eye())

    def apply(self, data):
        self._start()
        self._buffer.calibration_apply_data(data)

    def discard_all(self, positions):
        """Remove the data that the eye tracker has for these points, and wait until that is done.

        An eye tracker adds the samples of a point to those that it has already, so that
        consecutive calibrations would otherwise not be independent of each other.
        """
        for pos in positions:
            self.discard(pos)
        for _ in positions:
            self.wait('DiscardData')
        # The eye tracker works in order, so a collection that was abandoned earlier is done
        # now. Forget its result, or it would be taken for that of the first point
        self._pending = [r for r in self._pending if r.work_item.action != 'CollectData']

    # ---- results ----

    def poll(self, action):
        """The result of an action, or None if there is none yet. Raises an error if the action failed.

        Failures of ``CollectData`` and ``ApplyCalibrationData`` are for the caller to handle.
        """
        timeout = self._tracker.settings.calibration_timeout
        if _time.perf_counter() - self._started > timeout:
            raise TittaError(f'Timed out after {timeout:g} seconds waiting for the eye tracker ({action}).')
        for k, result in enumerate(self._pending):
            if result.work_item.action == action:
                del self._pending[k]
                break
        else:
            result = self._buffer.calibration_retrieve_result()
            if result is None:
                return None
            if result.work_item.action != action:
                # A cancelled collection may finish during a discard
                if (action, result.work_item.action) != ('DiscardData', 'CollectData'):
                    self._pending.append(result)
                return None
        if result.status != 0 and action not in ('CollectData', 'ApplyCalibrationData'):
            raise TittaError(f'The eye tracker could not do {action}: {result.status_string}')
        field = {'Compute': 'calibration_result', 'GetCalibrationData': 'calibration_data'}.get(action)
        if field:
            payload = get(result, field)
            if payload is None or not len(payload) or action == 'Compute' and not ('status' in payload and 'points' in payload):
                raise TittaError(f'{action} returned no {field} ({result.status_string}).')
            if action == 'Compute':
                # After the second of two monocular calibrations, this can be success for both eyes
                eyes = snapshot_eyes(payload)
                if eyes is not None:
                    self.set_calibrated_eyes(eyes)
        return result

    def wait(self, action):
        """The result of an action."""
        result = self.poll(action)
        if result is None and action != 'Exit':
            # Ignore the key press that got us here, escape can be the key to start a recalibration
            self._cancelled()
        while result is None:
            if action != 'Exit' and self._cancelled():
                raise CalibrationAborted(f'Cancelled while waiting for the eye tracker ({action}).')
            _time.sleep(.001)
            result = self.poll(action)
        return result

    # ---- calibration mode ----

    def enter(self):
        self._start()
        if not self._buffer.enter_calibration_mode(self._eye() is not None):
            raise TittaError('Could not enter calibration mode, it is already active.')
        self.wait('Enter')
        self.set_calibrated_eyes((False, False))

    def leave(self):
        """Returns False if calibration mode was not active."""
        self._start()
        left = self._buffer.leave_calibration_mode()
        if left:
            self.wait('Exit')
        self._pending = []
        return bool(left)

    def clear(self):
        """Remove the calibration of both eyes."""
        self.leave()
        self.enter()

    def reset(self):
        """Leave calibration mode if it is active, and forget all results of earlier actions."""
        self._buffer.leave_calibration_mode(True)
        while self._buffer.calibration_retrieve_result() is not None:
            pass
        self._pending = []

    # ---- which eyes ----

    def begin_eye_history(self):
        tracker = self._tracker
        tracker.eye_history = Struct(system_time_stamp=np.array([self._buffer.system_timestamp], np.int64),
                                     calibrated_eyes=np.array(tracker.calibrated_eyes, bool)[:, None])

    def set_calibrated_eyes(self, eyes):
        """Set for which eyes the eye tracker has a calibration. None if that is not known."""
        tracker = self._tracker
        eyes = np.array((False, False) if eyes is None else eyes, bool)
        if np.array_equal(tracker.calibrated_eyes, eyes):
            return
        tracker.calibrated_eyes = eyes
        history = tracker.eye_history
        history.system_time_stamp = np.append(history.system_time_stamp, np.int64(self._buffer.system_timestamp))
        history.calibrated_eyes = np.column_stack([history.calibrated_eyes, eyes])

    def set_eye(self, eye):
        """Set which eye to calibrate. Calibration mode stays as it is."""
        check_eye(self._tracker, eye)
        self._tracker.calibration_eye = eye
        self._tracker.send_message(f'CHANGE SETUP to {eye_label(eye)}')

    def switch_eye(self, eye):
        """Change which eye to calibrate. Returns whether this removed the calibration that was active."""
        previous = self._tracker.calibration_eye
        if eye == previous:
            return False
        self.set_eye(eye)
        # Both single eyes use the same mode. Staying in it keeps the calibration of the other eye
        if (eye == 'both') != (previous == 'both') and self.leave():
            self.enter()
            return True
        return False

    # ---- stored calibrations ----

    def start_load(self, attempt, number):
        """Load the calibration of an attempt, and use its eye.

        Returns whether an action was started, for which to wait with ``'ApplyCalibrationData'``.
        If not, the calibration is already active. Also returns whether the calibration that
        was active before has been removed. If not, it stays active if loading fails.
        """
        tracker, eye = self._tracker, attempt.eye
        data = get(attempt.cal, 'computed_cal')
        text = f'LOAD CALIBRATION ({eye_label(eye)}), calibration no. {number}'
        if data is None or not len(data):
            # A calibration without points. Clearing removes the calibration of both eyes, so
            # do not do that if only the other eye is calibrated
            tracker.send_message(text + ' (default, no calibration points)')
            cleared = self.switch_eye(eye)
            if (tracker.calibrated_eyes & eye_mask(eye)).any():
                self.clear()
                cleared = True
            return False, cleared
        tracker.send_message(text)
        cleared = self.switch_eye(eye)
        self.apply(data)
        return True, cleared

    def load(self, attempt, number):
        """Load the calibration of an attempt, use its eye, and wait until that is done."""
        started, _ = self.start_load(attempt, number)
        if started:
            result = self.wait('ApplyCalibrationData')
            if result.status != 0:
                raise TittaError(f'Error loading calibration: {result.status_string}')
            self.set_calibrated_eyes(snapshot_eyes(attempt.cal))


def without_other_eye(result, eye):
    """A calibration result, without the data of an eye that was not calibrated. The eye tracker always returns both."""
    for point in result.points:
        for name, use in zip(('left', 'right'), eye_mask(eye)):
            if not use and name in point.samples:
                del point.samples[name]
    return result


def check_eye(tracker, eye):
    eye_mask(eye)       # raises an error for something else
    if eye != 'both' and not tracker.has_cap('CanDoMonocularCalibration'):
        raise ValueError(f'You requested calibration of only the {eye} eye, but this {tracker.settings.tracker} does not support '
                         "monocular calibrations. Use 'both'.")


@contextlib.contextmanager
def preserved(tracker, actions, kind, clean_up=()):
    """Restore the state of the eye tracker and of Titta at the end of a calibration procedure.

    Yields an object. When the procedure is done, call its ``restore_device()`` and set its
    ``complete`` to True. Otherwise it was aborted: calibration mode is then left, and the
    changes of the calibrated eyes are still stored. ``clean_up`` are functions to call in
    that case.
    """
    buffer = tracker.buffer
    streams = [s for s in STREAMS if buffer.has_stream(s) and buffer.is_recording(s)]
    as_gif = 'eye_image' in streams and buffer.eye_images_as_gif()
    frequency, mode, settings = tracker.frequency, tracker.tracking_mode, tracker.settings
    if not (np.isscalar(settings.calibration_timeout) and 0 < settings.calibration_timeout < math.inf):
        raise ValueError('settings.calibration_timeout must be a positive number of seconds.')
    # Both calibration interfaces need eye openness, for the head display
    openness = tracker._configure_eye_openness(buffer, True)

    def restore_device():
        # Some eye trackers (Spark) change their frequency by themselves during calibration
        if tracker.frequency != frequency:
            tracker.frequency = frequency
        if tracker.tracking_mode != mode:
            tracker.tracking_mode = mode

    def store_aborted():
        # Never assume here that an action of the eye tracker was successful
        history, tracker.eye_history = tracker.eye_history, None
        if history is not None and len(history.system_time_stamp) > 1:
            tracker.calibrate_history.append(Struct(
                type=kind, aborted=True, attempt=[], selected_cal=math.nan, calibrated_eyes=tracker.calibrated_eyes,
                eye_history=history, system_time_stamp=int(history.system_time_stamp[-1])))

    def restore_streams():
        for stream in streams:
            _attempt(lambda: buffer.start(stream, as_gif=as_gif) if stream == 'eye_image' else buffer.start(stream))

    state = types.SimpleNamespace(complete=False, restore_device=restore_device)
    try:
        yield state
    finally:
        if not state.complete:
            for step in (*clean_up, actions.reset, store_aborted, tracker.stop_record_all,
                         lambda: tracker.set_options(settings), restore_device):
                _attempt(step)
        if openness is not None:
            _attempt(lambda: buffer.set_include_eye_openness_in_gaze(openness))
        restore_streams()


def _attempt(step):
    try:
        step()
    except Exception as e:
        warnings.warn(f'Problem when restoring the eye tracker: {e}')
