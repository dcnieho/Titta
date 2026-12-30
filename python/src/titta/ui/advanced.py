"""The advanced calibration procedure of :meth:`titta.Titta.calibrate_advanced`."""
import contextlib
import time as _time
import warnings

import numpy as np

from ..calibration.actions import check_eye, preserved, without_other_eye
from ..calibration.advanced_state import FINISH, AdvancedCalState
from ..calibration.controller import PointEvent
from ..calibration.point_sequence import Point
from ..calibration.records import EXIT, SKIP
from ..errors import CalibrationAborted
from ..quality import effective_frequency, get_validation_quality_message, process_validation, validation_window
from ..struct import Struct, get
from ..time import now
from .advanced_screen import AdvancedScreen
from .interface import open_interface
from .plots import show_plots
from .standard import store_session


def calibrate_advanced(tracker, win, eye, previous, controller):
    """See :meth:`titta.Titta.calibrate_advanced`."""
    if not isinstance(win, (list, tuple)) or len(win) != 2:
        raise ValueError('The advanced calibration needs two windows, that of the participant and that of the operator.')
    # 'manual' is the name in old recordings
    if previous is not None and get(previous, 'type') not in ('advanced', 'manual'):
        raise ValueError('Only previous calibrations of calibrate_advanced() can be loaded, not those of calibrate().')
    selection = None
    if previous is not None:
        selected = np.ravel(previous.selected_cal)
        if len(selected) == 2 and not np.isnan(selected).any():
            selection = tuple(int(x) for x in selected)
    if eye is None:
        eye = 'both' if selection is None else previous.attempt[selection[0] - 1].eye
    check_eye(tracker, eye)
    with open_interface(tracker, win, 'advcal') as ui, preserved(tracker, ui.actions, 'advanced', [ui.clean_up_points]) as state, \
            _shut_down(controller):
        tracker.calibration_eye = eye
        ui.actions.begin_eye_history()
        # Unlike the standard calibration, this always starts without a calibration
        ui.actions.reset()
        ui.actions.enter()
        tracker.stop_record_all()
        session = Struct(previous)
        session.type, session.selected_cal, session.was_skipped = 'advanced', np.full(2, np.nan), False
        _Procedure(ui, session, selection, controller).run()
        if session.status == EXIT:
            raise CalibrationAborted('The operator stopped the experiment from the calibration interface.')
        session.was_skipped = session.status == SKIP
        ui.actions.leave()
        tracker.send_message(get_validation_quality_message(session))
        state.restore_device()
        store_session(tracker, session)
        state.complete = True
    return session


@contextlib.contextmanager
def _shut_down(controller):
    try:
        yield
    finally:
        if hasattr(controller, 'shutdown'):
            try:
                controller.shutdown()
            except Exception as e:      # do not lose the calibration, or hide another error
                warnings.warn(f'The controller could not be shut down: {type(e).__name__}: {e}', stacklevel=2)


class _Procedure:
    """Lets the operator, a controller and the eye tracker work with an ``AdvancedCalState``.

    The state determines what is possible and makes the records, see there. The interface is
    :class:`AdvancedScreen`.
    """

    def __init__(self, ui, session, selection, controller):
        self.ui = ui
        self.tracker = ui.tracker
        self.controller = controller
        self._session = session
        self._selection = selection
        self._tick = 0
        settings = ui.settings
        has_auto = [controller is not None and bool(controller.can_control(stage)) for stage in ('cal', 'val')]
        self._use_controller = any(has_auto)
        if controller is not None and not self._use_controller:
            raise ValueError('The controller can neither calibrate nor validate. Did you tell it which points to use?')
        self.state = AdvancedCalState(settings.advcal.cal.point_pos, settings.advcal.val.point_pos, ui.participant.size,
                                      self.tracker.calibration_eye, settings.tracker, settings.advcal.cal.auto_calibrate, has_auto)
        self._has_auto = dict(zip(('cal', 'val'), has_auto))

    def run(self):
        """Run until the operator closes the interface. Fills in the session."""
        ui, tracker, state, session = self.ui, self.tracker, self.state, self._session
        buffer, setup = tracker.buffer, ui.settings.advcal
        start = tracker.send_message('START ADVANCED CALIBRATION ROUTINE')
        buffer.start('gaze')
        buffer.start('positioning')
        if setup.do_record_eye_images and buffer.has_stream('eye_image'):
            buffer.start('eye_image')
        if setup.do_record_ext_signal and buffer.has_stream('external_signal'):
            buffer.start('external_signal')
        buffer.start('time_sync')

        screen = AdvancedScreen(ui, state, self._has_auto)
        try:
            if self._selection is None:
                state.start()
            else:
                state.start(session.attempt, self._selection)
            self._run_requests()
            ui.screens.show_cursor()
            ui.input.reset()
            flips = self._show(screen)
        finally:
            screen.close()

        # Find out which calibration the eye tracker has at the end. Not when aborting, then
        # leave calibration mode right away
        while state.finished != EXIT and state.pending is not None:
            if not self._check_tracker():
                _time.sleep(.001)
        self._log_frame_messages()
        session.flips = np.array(flips) / 1e6       # in seconds, as in MATLAB
        session.attempt, session.status = state.attempts, state.finished
        session.selected_cal = np.array([state.k_cal, state.which_cal], float)
        self._notify(state.stage, state.stage, None, f'{state.stage}_finished', session)

        ui.clean_up_points()
        ui.screens.show_cursor(False)
        buffer.stop('positioning')
        buffer.stop('gaze')
        tracker.send_message('STOP ADVANCED CALIBRATION ROUTINE')
        buffer.clear('positioning')     # it has no timestamps
        if screen.has_images:
            buffer.stop('eye_image')
        if buffer.has_stream('external_signal'):
            buffer.stop('external_signal')
        session.all_data = tracker.consume_all_data(start)
        tracker.stop_record_all()
        tracker.clear_all_buffers(start)

    def _show(self, screen):
        """Show the interface. Returns the times of the flips."""
        ui, state = self.ui, self.state
        flips = [now()]
        update = True
        while state.finished is None:
            if update:
                if screen.show_plots:
                    screen.show_plots = False
                    status = show_plots(ui, state.validation()[1], True, self._draw_during_plots)
                    if status is not None:
                        state.perform(next(name for name, s in FINISH.items() if s == status))
                        break
                    screen.new_status = True    # it may have missed one
                if state.phase in ('computing', 'loading'):
                    self._check_tracker()
                state.start_next()
                self._run_requests()
                screen.update()
            self._tick += 1
            self._advance(flips[-1])
            commands = []
            if self._use_controller:
                commands = self.controller.tick() or []
                screen.set_controller_status(self.controller.status_text(screen.new_status))
            screen.draw(self._draw_controller)
            ready = False
            if state.active is not None:
                p, points = state.active.point, state.points[state.stage]
                draw = ui.display.draw_function
                if getattr(draw, 'covers_window', False) or draw is not None and self._use_controller and not getattr(
                        self.controller, 'visible_with_point', True):
                    ui.participant.fill(ui.display.bg_color)
                point = Point(p, tuple(points.pos[p - 1].tolist()), tuple(points.pix[p - 1].tolist()), None)
                ready = ui.draw_point('new' if state.active.is_new else 'draw', point, self._tick, state.stage)
            time = ui.flip()
            flips.append(time)
            self._log_frame_messages(time)
            if state.active is not None:
                state.point_drawn(ready, time)
                self._run_requests()
            state.run_commands(commands)
            screen.handle_input()
            self._run_requests()
            update = screen.needs_update or state.has_changes() or state.phase in ('computing', 'loading')
        return flips

    def _advance(self, flip_time):
        """See whether the eye tracker is done with a point, or whether the active point has been shown long enough."""
        state, point = self.state, self.state.active
        setup = getattr(self.ui.settings.advcal, state.stage)       # a controller can change it
        if state.pending is not None and state.pending.kind == 'DiscardData':
            self._check_tracker()
        elif point is None or point.ready_time is None or flip_time <= point.ready_time + setup.pace_duration * 1e6:
            return
        elif point.phase == 'displaying':
            state.begin_sampling(flip_time)
            self._run_requests()
        elif state.stage == 'cal':
            self._check_tracker()
        elif flip_time >= point.start_time + setup.collect_duration * 1e6:
            gaze = validation_window(self.tracker.buffer, point.start_time, setup.collect_duration, effective_frequency(self.ui.settings))
            if gaze is not None:    # else, not all samples have arrived yet
                state.complete_validation(gaze)
                self._run_requests()

    # ---- controller ----

    def _draw_controller(self, for_operator=True):
        if not self._use_controller:
            return
        ui = self.ui
        for canvas in (ui.operator, ui.participant):
            canvas.release()
        ui.participant.activate()
        self.controller.draw(ui.participant.win, ui.operator.win if for_operator else None, self._tick, ui.screens.scale)

    def _draw_during_plots(self):
        """The controller cannot give commands now, but may have something to show or a reward to stop."""
        self._tick += 1
        if self._use_controller:
            self.controller.tick()
            self._draw_controller(False)

    # ---- eye tracker ----

    def _check_tracker(self):
        """Process the result of the outstanding action of the eye tracker, if it is there. Returns whether it was."""
        state, tracker = self.state, self.tracker
        kind = state.pending.kind
        result = self.ui.actions.poll(kind)
        if result is None:
            return False
        extra = None
        if kind == 'Compute':       # also removes it from the event that is sent to the controller
            extra = without_other_eye(result.calibration_result, tracker.calibration_eye)
        elif kind == 'GetCalibrationData':
            extra = tracker.calibrated_eyes
        state.complete(result, extra)
        self._run_requests()
        return True

    def _run_requests(self):
        """Carry out what the state requests, see there. That can lead to new requests."""
        tracker, state, actions = self.tracker, self.state, self.ui.actions
        while requests := state.take_requests():
            for kind, *args in requests:
                if kind == 'message':
                    tracker._store_message(*args)
                elif kind == 'notify':
                    self._notify(*args)
                elif kind == 'tracker':
                    action, argument = args
                    if action in ('Compute', 'GetCalibrationData'):
                        {'Compute': actions.compute, 'GetCalibrationData': actions.get_data}[action]()
                    else:
                        start = {'CollectData': actions.collect, 'DiscardData': actions.discard, 'ApplyCalibrationData': actions.apply}
                        start[action](argument)
                elif kind == 'reenter':
                    actions.clear()
                elif kind == 'eye':
                    actions.set_eye(*args)
                elif kind == 'calibrated_eyes':
                    actions.set_calibrated_eyes(*args)
                elif kind == 'aggregate':
                    val = state.validation_data()
                    if val is not None:
                        state.set_validation_quality(process_validation(tracker, val, self.ui.settings.advcal.val.collect_duration))
                elif kind == 'sequence_cleanup':
                    self.ui.clean_up_points('sequence_cleanup')

    def _log_frame_messages(self, time=None):
        """Messages about what is shown get the time of the flip."""
        for text in self.state.take_frame_messages():
            self.tracker._store_message(text, time)

    def _notify(self, which, stage, point, event, result):
        function = getattr(self.ui.settings.advcal, which).point_notify_function
        if function is None and self.controller is None:
            return
        pos = pix = None
        if point is not None:
            points = self.state.points[stage]
            pos, pix = tuple(points.pos[point - 1].tolist()), self.ui.psychopy_pixels(points.pix[point - 1].tolist())
        event = PointEvent(self.tracker, event, stage, point, pos, pix, result)
        if self.controller is not None:
            self.controller.receive_update(event)
        if function is not None:
            function(event)
