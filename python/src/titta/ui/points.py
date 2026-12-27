"""Showing calibration and validation points, while collecting their data."""
import math
import random

import numpy as np

from ..calibration.actions import without_other_eye
from ..calibration.controller import PointEvent
from ..calibration.point_sequence import Point, PointSequence
from ..calibration.records import RESTART, SETUP, new_record
from ..errors import CalibrationAborted
from ..eyes import eye_mask, get_eyes_to_use
from ..quality import effective_frequency, validation_window
from ..time import now
from .eye_images import EyeImages
from .gaze import draw_fix_points, draw_gaze


def show_points(ui, stage, tick=-1, last_flip=None, is_clean=False):
    """Show all points of a stage (``'cal'`` or ``'val'``), collect data, and compute the calibration.

    ``tick`` and ``last_flip`` continue a sequence. ``is_clean`` tells that the eye tracker
    cannot have data for the points yet. Returns the record, the last tick, and the time of
    the last flip. The record's status is

    - 1: done. Whether the calibration was successful is in ``record.result.status``
    - 2: skip calibration (shift-s)
    - -1: start again (r)
    - -3: back to setup (escape)
    - -5: stop (shift-escape)
    """
    is_cal = stage == 'cal'
    settings, tracker, buffer = ui.settings, ui.tracker, ui.tracker.buffer
    setup = settings.cal if is_cal else settings.val
    record = new_record('standard_cal' if is_cal else 'standard_val')
    ui.input.reset()    # ignore what is already pressed
    if not len(setup.point_pos):
        return record, tick, last_flip

    points = _points(setup, ui.participant.size)
    view = _OperatorView(ui, points, stage) if ui.has_operator else None
    if setup.do_random_point_order:
        random.shuffle(points)

    def message(what, time=None, with_tracker=False):
        p = sequence.point
        more = f', in tracker space: {p.tracker[0]:.3f} {p.tracker[1]:.3f}' if with_tracker else ''
        tracker._store_message(f'POINT {what} {p.id} ({p.pix[0]:.0f} {p.pix[1]:.0f}{more})', time)

    def draw(command, tick, highlight):
        ui.fill(settings.cal.bg_color, settings.ui.operator.cal.bg_color)
        if view:
            view.draw(highlight)
        return ui.draw_point(command, sequence.point, tick, stage)

    try:
        if is_cal and not is_clean:
            ui.actions.discard_all([p.tracker for p in points])
        # Pace is in ticks, which are flips of the participant's screen
        pace = math.ceil(setup.pace_duration * ui.screens.refresh_rate)
        sequence = PointSequence(points, is_cal, pace, settings.cal.auto_pace, tick == -1)
        flips = [now() if last_flip is None else last_flip]
        while True:
            tick += 1
            if sequence.is_done:
                if sequence.point and setup.point_notify_function is not None:
                    p = sequence.point
                    setup.point_notify_function(PointEvent(tracker, f'{stage}_collect_done', stage, p.id, p.pos, ui.psychopy_pixels(p.pix),
                                                           sequence.results[-1] if is_cal else None))
                if not sequence.next():
                    break
            ready = draw(sequence.draw_command(), tick, sequence.point)
            time = ui.flip()
            flips.append(time)
            now_on, now_ready = sequence.shown(time, tick, ready)
            if now_on:
                message('ON', time)
            if now_ready:
                message('READY', time)

            events = ui.input.read()
            status = ui.shortcuts(events)
            if status is None and not events.shift and 'escape' in events.keys:
                status = SETUP
            elif status is None and 'r' in events.keys:
                status = RESTART
            if status is not None:
                record.status = status
                break
            if 'space' in events.keys and ready:
                sequence.accept()
                message('MANUALACCEPT')
            elif 'backspace' in events.keys and sequence.redo():
                message('REDO')

            if not sequence.can_collect(tick):
                continue
            start = not sequence.is_collecting
            if is_cal:
                if not start:
                    result = ui.actions.poll('CollectData')
                    if result is not None:
                        message('COLLECTED' if result.status == 0 else 'FAILED', with_tracker=True)
                        start = sequence.received_result(result)    # immediately try again?
                if start:
                    ui.actions.collect(sequence.point.tracker)
                    sequence.start_collecting(time)
                    message('COLLECTING', with_tracker=True)
            else:
                if start:
                    sequence.start_collecting(time)
                    message('COLLECTING', with_tracker=True)
                if time >= sequence.collect_start + setup.collect_duration * 1e6:
                    gaze = validation_window(buffer, sequence.collect_start, setup.collect_duration, effective_frequency(settings))
                    if gaze is not None:    # else, not all samples have arrived yet
                        sequence.received_data(gaze)
                        message('COLLECTED', with_tracker=True)

        if is_cal and record.status == 1:
            # Meanwhile, the last point stays on the screen
            tick = _compute(ui, record, lambda tick: draw('draw', tick, None), tick)
        time = _show_background(ui)
        flips.append(time)
        tracker._store_message(f'POINT OFF {sequence.point.id}', time)
        sequence.finish(time)
        sequence.add_to(record)
        record.flips = np.array(flips) / 1e6    # in seconds, as in MATLAB
    finally:
        if view:
            view.close()
    return record, tick, time


def _points(setup, size):
    tracker = setup.point_pos if setup.point_pos_tracker_space is None else setup.point_pos_tracker_space
    return [Point(k, tuple(pos), tuple(pix), tuple(t)) for k, (pos, pix, t) in
            enumerate(zip(setup.point_pos.tolist(), (setup.point_pos * size).tolist(), tracker.tolist()), 1)]


def _show_background(ui):
    ui.fill(ui.settings.cal.bg_color, ui.settings.ui.operator.cal.bg_color)
    return ui.flip()


def _compute(ui, record, draw, tick):
    """Compute the calibration and get its data, while keeping what is on the screen alive.

    Fills in the record. If the calibration was not successful, only ``result``. The flips
    are not recorded. Returns the last tick.
    """
    ui.actions.compute()
    computed = data = None
    while data is None:
        tick += 1
        draw(tick)
        ui.flip()
        if 'escape' in ui.input.read().keys:
            raise CalibrationAborted('Cancelled while the calibration was computed.')
        if computed is not None:
            data = ui.actions.poll('GetCalibrationData')
            continue
        computed = ui.actions.poll('Compute')
        if computed is not None:
            if not is_success(computed.calibration_result):
                break
            ui.actions.get_data()
    record.result = without_other_eye(computed.calibration_result, ui.tracker.calibration_eye)
    if data is not None:
        record.computed_cal = data.calibration_data
        record.calibrated_eyes = ui.tracker.calibrated_eyes
    return tick


def is_success(result):
    """Also for one eye, such as ``'successLeftEye'``."""
    return result.status.lower().startswith('success')


class _OperatorView:
    """What the operator sees: all points, live gaze and eye images."""

    def __init__(self, ui, points, stage):
        self._ui = ui
        settings, buffer = ui.settings, ui.tracker.buffer
        self._positions = {p.id: ui.to_operator(np.array(p.pix)) for p in points}
        eyes = eye_mask(ui.tracker.calibration_eye)
        if stage == 'val':
            eyes = eyes & get_eyes_to_use(ui.tracker)
        self._colors = [c if use else None for c, use in zip(settings.ui.operator.cal.eye_colors, eyes)]
        self._images = self._start = None
        self._record = settings.cal.do_record_eye_images
        if buffer.has_stream('eye_image'):
            canvas = ui.operator
            self._images = EyeImages(canvas, canvas.center[0], settings.ui.operator.setup.eye_image_margin,
                                     ui.tracker.eye_image_canvas_size, center_y=canvas.center[1])
            if not self._record:
                self._start = buffer.system_timestamp
                buffer.start('eye_image')

    def draw(self, highlight):
        """``highlight`` is the point that is being shown, if any."""
        canvas, settings, buffer = self._ui.operator, self._ui.settings, self._ui.tracker.buffer
        setup, duration = settings.ui.operator.cal, settings.ui.operator.gaze_history_duration
        gaze = buffer.peek_n('gaze', math.ceil(duration * effective_frequency(settings)))
        if self._images:
            # Those that are being recorded stay in the buffer
            self._images.update(buffer.peek_n('eye_image', 4) if self._record else buffer.consume_time_range('eye_image', self._start))
            self._images.draw(gaze)
        if highlight:
            canvas.discs([self._positions[highlight.id]], setup.fix_back_size * 1.5, (255, 0, 0, 255))
        draw_fix_points(canvas, list(self._positions.values()), setup)
        screens = self._ui.screens
        draw_gaze(canvas, gaze, duration, self._colors, np.array(self._ui.participant.size), screens.scale, screens.offset)

    def close(self):
        if self._images:
            self._images.close()
            if not self._record:
                buffer = self._ui.tracker.buffer
                buffer.stop('eye_image')
                buffer.clear_time_range('eye_image', self._start)
