"""The standard calibration procedure of :meth:`titta.Titta.calibrate`."""
import math

import numpy as np

from ..calibration.actions import check_eye, preserved
from ..calibration.records import (CONTINUE, EXIT, RESTART, RESULTS, REVALIDATE, SETUP, SKIP, eye_label, new_record,
                                   timestamp)
from ..errors import CalibrationAborted
from ..eyes import eye_mask
from ..quality import get_validation_quality_message, process_validation
from ..struct import Struct, get
from .interface import open_interface
from .points import is_success, show_points
from .results import show_results, usable
from .setup import show_setup

ENTER, LEAVE = 1, 2     # flags


def calibrate(tracker, win, eye, flag, previous):
    """See :meth:`titta.Titta.calibrate`."""
    if flag not in (1, 2, 3):
        raise ValueError('The flag must be 1, 2 or 3.')
    selected = _selected(previous)
    if selected and previous.type != 'standard':
        raise ValueError('Only previous calibrations of calibrate() can be loaded, not those of calibrate_advanced().')
    if eye is None:
        eye = previous.attempt[selected - 1].eye if selected else 'both'
    check_eye(tracker, eye)
    with open_interface(tracker, win) as ui, preserved(tracker, ui.actions, 'standard', [ui.clean_up_points]) as state:
        tracker.calibration_eye = eye
        ui.actions.begin_eye_history()
        if flag & ENTER:
            ui.actions.reset()
        tracker.stop_record_all()
        session = _copy(previous) if selected else Struct()
        entered = _run(ui, session, selected, flag)
        # Also leave if we entered calibration mode, but the operator skipped calibration
        if tracker.buffer.is_in_calibration_mode() and (flag & LEAVE or session.was_skipped and entered):
            ui.actions.leave()
        state.restore_device()
        store_session(tracker, session)
        state.complete = True
    return session


def _selected(session):
    """Number of the selected attempt, or 0."""
    selected = np.atleast_1d(get(session, 'selected_cal', [])) if session is not None else []
    return int(selected[0]) if len(selected) and selected[0] > 0 else 0


def _copy(session):
    """Validations can be added, which should not change what the user has."""
    out = Struct(session)
    out.attempt = [Struct(a) for a in session.attempt]
    for attempt in out.attempt:
        attempt.val = list(attempt.val or [])
    return out


def _run(ui, session, number, flag):
    """Calibrate until the operator accepts a calibration or skips. Returns whether calibration mode was entered.

    ``session`` is filled in. ``number`` is that of the attempt in it to load, or 0.
    """
    tracker = ui.tracker
    start_with_setup = ui.settings.ui.start_screen == 1
    entered = False
    show_previous = False
    active = None       # number of the calibration that the eye tracker uses, if it is one of ours
    session.type, session.selected_cal, session.was_skipped = 'standard', math.nan, False
    if number:
        if flag & ENTER:    # else it should have been entered already
            ui.actions.enter()
            entered = True
        ui.actions.load(session.attempt[number - 1], number)
        active = number
        show_previous = not start_with_setup
    else:
        session.attempt = []
    attempts = session.attempt

    def finish(skipped):
        session.was_skipped = skipped
        # When skipping, there can still be an active calibration of an earlier attempt
        session.selected_cal = math.nan if active is None else active
        return entered

    new = True      # start a new attempt, instead of validating the current one again
    while True:
        if new:
            attempt = new_record('standard_attempt')
            attempt.timestamp, attempt.device = timestamp(), ui.settings.tracker
            attempts.append(attempt)
            number = len(attempts)
        else:
            attempt = attempts[number - 1]

        if start_with_setup:
            status, lost = show_setup(ui, bool(usable(attempts)))
            attempt.setup_status = status
            if lost:
                active = None
            if status == EXIT:
                raise _aborted()
            if status == SKIP:
                return finish(True)
            show_previous = status == RESULTS

        if not show_previous:
            # Only enter now, so that the previous calibration survives skipping at setup
            if flag & ENTER and not entered:
                ui.actions.enter()
                entered = True
            _calibrate_and_validate(ui, attempt, number)
            is_calibrated = attempt.cal.status == 1
            if is_calibrated:
                active = number     # also if the operator leaves during validation
            status = attempt.status
            if status == EXIT:
                raise _aborted()
            if status == SKIP:
                return finish(True)
            if status in (RESTART, SETUP):
                start_with_setup = status == SETUP
                new = start_with_setup or not is_calibrated     # else restart validation
                continue
            tracker.send_message(get_validation_quality_message(attempt, number))

        show_previous = False
        number, lost = show_results(ui, attempts, active)
        active = None if lost else number
        status = attempts[number - 1].val_review_status
        if status == EXIT:
            raise _aborted()
        if status in (CONTINUE, SKIP):
            return finish(status == SKIP)
        start_with_setup = status == SETUP
        new = status != REVALIDATE


def _aborted():
    return CalibrationAborted('The operator stopped the experiment from the calibration interface.')


def _calibrate_and_validate(ui, attempt, number):
    """Do the calibration if the attempt has none, and then a validation. Fills in the attempt."""
    tracker, buffer, settings = ui.tracker, ui.tracker.buffer, ui.settings
    is_cal = attempt.cal is None
    attempt.eye = tracker.calibration_eye
    eye = eye_label(attempt.eye)
    cal_label = f'({eye}), calibration no. {number}'
    val_label = f'{cal_label}, validation no. {len(attempt.val) + 1}'
    start = tracker.send_message(f'START CALIBRATION ROUTINE {cal_label}' if is_cal else f'START VALIDATION ROUTINE {val_label}')
    buffer.start('gaze')
    if settings.cal.do_record_eye_images and buffer.has_stream('eye_image'):
        buffer.start('eye_image')
    if settings.cal.do_record_ext_signal and buffer.has_stream('external_signal'):
        buffer.start('external_signal')
    buffer.start('time_sync')

    tick, last_flip = -1, None
    if is_cal:
        # Entering calibration mode already removed all data, but only the first attempt uses that
        attempt.cal, tick, last_flip = show_points(ui, 'cal', is_clean=number == 1)
        cal = attempt.cal
        cal.data = tracker.consume_all_data(start)
        cal.timestamp = timestamp()
        if cal.status == 1:
            if not len(settings.cal.point_pos):
                # Without points, nothing was computed. A calibration for this eye that is still
                # active must be removed. That also removes the one for the other eye, so
                # don't do it if only that eye is calibrated
                if (tracker.calibrated_eyes & eye_mask(attempt.eye)).any():
                    ui.actions.clear()
                tracker.send_message(f'NO CALIBRATION POINTS, DEFAULT APPLIED {cal_label}')
            elif is_success(cal.result):
                tracker.send_message(f'CALIBRATION SUCCEEDED {cal_label}')
            else:
                cal.status = SETUP
                tracker.send_message(f'CALIBRATION FAILED {cal_label}')
                _show_error(ui)
        tracker.send_message(f'STOP CALIBRATION ROUTINE {cal_label}')
        if cal.status != 1:
            tracker.stop_record_all()
            tracker.clear_all_buffers(start)
            if cal.status != RESTART:
                # When restarting, an animated point can move back to the start
                ui.clean_up_points()
                ui.clear()
            attempt.status = cal.status
            return
        val_start = tracker.send_message(f'START VALIDATION ROUTINE {val_label}')
        tracker.clear_all_buffers(start)
        start = val_start

    val, _, _ = show_points(ui, 'val', tick, last_flip)
    attempt.val.append(val)
    tracker.send_message(f'STOP VALIDATION ROUTINE {val_label}')
    val.all_data = tracker.consume_all_data(start)
    val.timestamp = timestamp()
    tracker.stop_record_all()
    tracker.clear_all_buffers(start)
    if val.status == 1:
        process_validation(tracker, val, settings.val.collect_duration)
    if val.status != RESTART:
        ui.clean_up_points()
    attempt.status = val.status
    ui.clear()


def _show_error(ui):
    """Tell the operator that calibration failed, until a key is pressed."""
    setup, canvas, color = ui.settings.ui.cal.err_msg, ui.operator, ui.settings.cal.bg_color
    text = canvas.text(setup.string, setup, x_layout='center', wrap_at=setup.wrap_at).center_on(*canvas.center)
    ui.input.reset()
    while True:
        ui.fill(color, color)
        text.draw()
        ui.flip()
        if ui.input.read().keys:
            return


def store_session(tracker, session):
    """Add a completed session to the history, with a message about which calibration is used."""
    session.calibrated_eyes = tracker.calibrated_eyes
    session.eye_history, tracker.eye_history = tracker.eye_history, None
    session.system_time_stamp = tracker.buffer.system_timestamp
    text = 'none'
    selected = np.ravel(session.selected_cal)
    if selected[-1] > 0:    # 0 is the default calibration of the eye tracker
        text = 'attempt {:.0f}, cal {:.0f}'.format(*selected) if session.type == 'advanced' else f'no. {session.selected_cal}'
        text += ' (note that operator skipped instead of accepted calibration)' * session.was_skipped
    tracker.send_message(f'CALIBRATION ({eye_label(tracker.calibration_eye)}) APPLIED: {text}')
    tracker.calibrate_history.append(session)
