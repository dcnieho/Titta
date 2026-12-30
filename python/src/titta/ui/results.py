"""The screen with the results of a validation."""
import warnings

import numpy as np

from ..calibration.records import CONTINUE, EXIT, RESTART, REVALIDATE, SETUP
from ..eyes import eye_mask, snapshot_eyes
from ..quality import latest_validation
from . import rects
from .button import Button, key_names, place_row
from .gaze import draw_fix_points
from .menu import Menu
from .plots import show_plots
from .quality_text import average_text, menu_text, point_text
from .setup import corners

POINT_AREA = 80     # size of the area around a point in which the mouse shows its quality


def usable(attempts):
    """Numbers of the attempts with a completed validation."""
    return [k for k, attempt in enumerate(attempts, 1) if latest_validation(attempt)[0] is not None]


def show_results(ui, attempts, number):
    """Show the validation of attempt ``number``, and let the operator choose another one or decide what to do next.

    ``number`` counts from 1, and is None if no calibration is active. Stores in the attempt
    that was selected at the end whether to continue (1), skip (2), calibrate again (-1),
    validate again (-2), go to setup (-3) or stop (-5). Returns the number of that attempt,
    and whether the eye tracker no longer has its calibration, because loading failed.
    """
    choices = usable(attempts)
    if choices and number not in choices:
        # The operator went from setup directly to the results
        number = choices[-1]
        ui.actions.load(attempts[number - 1], number)
    elif number in choices:
        # The eye may have been changed at setup without clearing the calibration
        ui.actions.switch_eye(attempts[number - 1].eye)
    screen = _Results(ui, attempts, number, choices)
    try:
        ui.screens.show_cursor()
        status = screen.run()
    finally:
        screen.show_gaze(False)
        ui.input.set_cursor()
        ui.screens.show_cursor(False)
    attempts[screen.number - 1].val_review_status = status
    return screen.number, screen.calibration_lost


class _Load:
    """A calibration that is being loaded."""

    def __init__(self, ui, attempts, number, is_restore):
        self.number = number
        self.is_restore = is_restore    # this is an attempt to get the previous calibration back
        # Without calibration points there is nothing to load, and it is active already. If
        # the previous calibration was not cleared, it stays active if loading fails
        self.started, self.cleared = ui.actions.start_load(attempts[number - 1], number)


class _Results:
    def __init__(self, ui, attempts, number, choices):
        self.ui = ui
        self.number = number            # the calibration that is active, and whose data are shown
        self.calibration_lost = False
        self._attempts = attempts
        self._choices = choices
        self._load = None               # not None while switching to another calibration
        self._show_cal = False          # calibration instead of validation data
        self._in_tracker_space = False
        self._gaze_start = None         # None if live gaze is not shown
        self._gaze_to_all = False
        settings, canvas = ui.settings, ui.operator
        self._has_tracker_space = settings.cal.point_pos_tracker_space is not None
        self._setup = settings.ui.operator.val if ui.has_operator else settings.ui.val

        b, margins = settings.ui.button.val, settings.ui.button.margins
        if ui.has_operator and not {'escape', 's', 'd', 'o'}.isdisjoint(key_names(b.togg_gaze)):
            raise ValueError("settings.ui.button.val.togg_gaze.accelerator cannot be 'escape', 's', 'd' or 'o', as these have "
                             'another function together with shift.')
        self._b = {name: Button(canvas, getattr(b, name), b.text, margins) for name in
                   ('recal', 'reval', 'continue_', 'selcal', 'setup', 'togg_gaze', 'togg_space', 'togg_cal', 'togg_plot')}
        self._b['selcal'].visible &= len(choices) > 1
        self._menu = Menu(canvas, settings.ui.val.menu, 900, close_keys=b.selcal.accelerator)
        if len(choices) > 1:
            self._menu.set_items([f'({k}): {self._menu_text(attempts[n - 1])}' for k, n in enumerate(choices, 1)],
                                 choices.index(number))
        self._corners = corners(ui.participant.size)
        message = settings.ui.val.wait_msg
        self._wait_text = ui.participant.text(message.string, message, x_layout='center').center_on(*ui.participant.center) \
            if ui.has_operator and message.string else None
        self._select()

    def _menu_text(self, attempt):
        val = latest_validation(attempt)[1]
        return menu_text(attempt.eye, self.ui.settings.ui.val.menu.text.eye_colors, val) if 'acc_1d' in val else \
            'no validation was performed'

    # ---- what is shown ----

    @property
    def _attempt(self):
        return self._attempts[self.number - 1]

    def _select(self):
        """Use the calibration ``self.number``."""
        attempt = self._attempt
        self._val = latest_validation(attempt)[1]
        val = self._val
        self._has_val = (val is not None and val.point_pos is not None and 'data_loss' in val
                         and bool(np.any(np.asarray(val.data_loss) < 100)))
        self._has_cal = attempt.cal.result is not None
        self._show_cal &= self._has_cal
        self._eyes = np.ravel(val.validated_eyes) if val is not None and 'validated_eyes' in val else eye_mask(attempt.eye)
        if self.number in self._choices:
            self._menu.active = self._choices.index(self.number)
        settings, b = self.ui.settings.ui.button.val, self._b
        b['togg_space'].visible = settings.togg_space.visible and self._has_tracker_space
        b['togg_cal'].visible = settings.togg_cal.visible and self._has_cal
        b['togg_plot'].visible = settings.togg_plot.visible and self._has_val
        self._place_buttons()
        self._update()

    def _place_buttons(self):
        b, (width, _) = self._b, self.ui.operator.size
        place_row([b[name] for name in ('recal', 'reval', 'continue_', 'selcal')], self.ui.operator.size)
        left = [b[name] for name in ('togg_space', 'togg_cal', 'togg_plot')]
        y = 5
        for button in left:
            if button.visible:
                w, h = button.size
                button.rect = (5, y, 5 + w, y + h)
                y += h + 15
        x = max(button.size[0] for button in left) + 30
        w, h = b['setup'].size
        b['setup'].rect = (x, 5, x + w, 5 + h)
        # At the right, but not further from the setup button than that is from the left
        x = min(width - x - w, width - b['togg_gaze'].size[0] - 30)
        w, h = b['togg_gaze'].size
        b['togg_gaze'].rect = (x, 5, x + w, 5 + h)

    def _update(self):
        """Prepare what is drawn, after the calibration or the view changed."""
        ui, attempt, val = self.ui, self._attempt, self._val
        canvas, setup = ui.operator, ui.settings.ui.val.avg.text
        if val is not None and 'acc_1d' in val:
            text = average_text(attempt.eye, setup.eye_colors, val)
        else:
            text = 'no validation was performed'
            self._show_cal = self._has_cal
        self._top_text = canvas.text(text, setup, y_align='top', v_spacing=setup.v_spacing).move(canvas.center[0], .02 * canvas.size[1])

        # Rows with id, x and y on the screen, x and y in tracker space
        size = np.array(ui.participant.size)
        if self._show_cal:
            # The points of the eye tracker are in some other order
            positions = np.array([np.ravel(p.position) for p in attempt.cal.result.points]).reshape(-1, 2)
            shown = np.atleast_2d(attempt.cal.point_pos)
            points = shown[[np.argmin(np.hypot(*(shown[:, 3:5] - p).T)) for p in positions]] if len(positions) else np.empty((0, 5))
        elif val is not None and val.point_pos is not None:
            points = np.atleast_2d(val.point_pos)
        else:
            points = np.empty((0, 5))
        points = np.array(points, np.float64)
        points[:, 1:3] /= size
        self._points = points
        self._positions = ui.to_operator((points[:, 3:5] if self._in_tracker_space else points[:, 1:3]) * size)

        # Lines from each point to the gaze positions
        self._lines = []
        for k, (eye, use) in enumerate(zip(('left', 'right'), self._eyes)):
            lines = [np.empty((0, 2, 2))]
            for p, (point, start) in enumerate(zip(points, self._positions)):
                gaze = self._gaze_of_point(p, eye) if use else None
                if gaze is None or not len(gaze):
                    continue
                if self._has_tracker_space and not self._in_tracker_space:
                    gaze = gaze - point[3:5] + point[1:3]       # relative to the point on the screen
                end = ui.to_operator(gaze * size)
                lines.append(np.stack([np.broadcast_to(start, end.shape), end], 1))
            self._lines.append((np.concatenate(lines), self._setup.eye_colors[k]))

        # Quality is shown when the mouse is on a point
        areas = self._has_tracker_space or not self._show_cal and self._has_val
        half = POINT_AREA * ui.screens.scale / 2
        self._areas = np.concatenate([self._positions - half, self._positions + half], 1) if areas else np.empty((0, 4))
        self._info = {}         # for each point of which the quality is shown, the text and its rectangle
        self._sticky = set()    # points that were clicked. Their quality stays

    def _gaze_of_point(self, p, eye):
        """Gaze positions that were used for a point, samples by 2."""
        if self._show_cal:
            samples = self._attempt.cal.result.points[p].samples
            if eye not in samples:
                return None
            used = np.array([v.lower() == 'validandused' for v in samples[eye].validity], bool)
            return np.asarray(samples[eye].position, np.float64).reshape(2, -1).T[used]
        gaze = self._val.gaze_data[p][eye].gaze_point if self._val.gaze_data else None
        return None if gaze is None else np.asarray(gaze.on_display_area, np.float64)[np.asarray(gaze.valid, bool)]

    # ---- the loop ----

    def run(self):
        """Returns the status."""
        ui = self.ui
        ui.input.reset()
        mouse = ui.input.mouse
        while True:
            if self._load is not None:
                status = self._check_load()
                if status is not None:
                    return status
            self._draw(mouse)
            ui.flip()
            events = ui.input.read()
            mouse = events.mouse
            if self._load is not None:
                # Ignore all other input, until the eye tracker is ready
                if events.shift and 'escape' in events.keys:
                    # The eye tracker completes loading anyway, so find out which calibration it has at the end
                    if ui.actions.wait('ApplyCalibrationData').status == 0:
                        ui.actions.set_calibrated_eyes(snapshot_eyes(self._attempts[self._load.number - 1].cal))
                    return EXIT
                continue
            status = self._handle(events)
            if status is not None:
                return status
            clickable = [b.rect for b in self._b.values()]
            ui.update_cursor(mouse, [*self._menu.rects, *clickable[:3]] if self._menu.is_open else clickable)

    def _switch_to(self, number, is_restore=False):
        self._load = _Load(self.ui, self._attempts, number, is_restore)

    def _check_load(self):
        """Returns a status if there is no calibration to go back to."""
        ui, load = self.ui, self._load
        result = ui.actions.poll('ApplyCalibrationData') if load.started else None
        if load.started and result is None:
            return None
        if result is not None and result.status != 0:
            warnings.warn(f'Error loading calibration: {result.status_string}')
            ui.tracker.send_message(f'CALIBRATION LOAD FAILED: {result.status_string}')
            if load.is_restore:
                self.calibration_lost = True
                return SETUP
            if load.cleared:
                # The previous one is gone, load it again. This also switches back to its eye
                self._switch_to(self.number, True)
                if self._load.started:
                    return None
            else:
                # The previous one is still active
                ui.actions.switch_eye(self._attempt.eye)
                self._load = None
                return None
        load, self._load = self._load, None
        self.number = load.number
        if load.started:
            ui.actions.set_calibrated_eyes(snapshot_eyes(self._attempt.cal))
        self._select()
        return None

    def show_gaze(self, show):
        """Switch live gaze on or off."""
        buffer = self.ui.tracker.buffer
        if show and self._gaze_start is None:
            self._gaze_start = buffer.system_timestamp
            buffer.start('gaze')
        elif not show and self._gaze_start is not None:
            buffer.stop('gaze')
            buffer.clear_time_range('gaze', self._gaze_start)
            self._gaze_start = None

    # ---- drawing ----

    def _draw(self, mouse):
        ui, b, canvas = self.ui, self._b, self.ui.operator
        ui.fill(ui.settings.ui.val.bg_color, ui.settings.ui.operator.val.bg_color)
        draw_fix_points(canvas, self._positions, self._setup)
        for lines, color in self._lines:
            canvas.lines(lines, 1, color)
        self._top_text.draw()
        on = {'selcal': self._menu.is_open, 'togg_gaze': self._gaze_start is not None, 'togg_space': self._in_tracker_space,
              'togg_cal': self._show_cal}
        for name, button in b.items():
            button.draw(mouse, on.get(name, False))
        self._menu.draw()
        self._draw_info(mouse)
        if self._gaze_start is not None:
            self._draw_gaze()
        elif self._wait_text is not None:
            self._wait_text.draw()

    def _draw_info(self, mouse):
        canvas, setup = self.ui.operator, self.ui.settings.ui.val.hover
        for p, (text, rect) in self._info.items():
            if p not in self._sticky:
                # Follow the mouse, but stay on the screen
                w, h = rects.size(rect)
                x, y = min(mouse[0], canvas.size[0] - w), min(mouse[1], canvas.size[1] - h)
                rect = (x, y, x + w, y + h)
                self._info[p] = text.center_on(*rects.center(rect)), rect
            canvas.rects(rect, setup.bg_color)
            text.draw()

    def _info_text(self, p):
        """Text about a point, with its rectangle."""
        settings, point = self.ui.settings.ui.val.hover, self._points[p]
        lines = []
        if self._show_cal or self._has_tracker_space:
            x, y = point[1:3] * self.ui.participant.size
            lines = [f'Position shown to participant: {x:.0f},{y:.0f} px (norm: {point[1]:.3f},{point[2]:.3f})',
                     f'Position in tracker space: {point[3]:.3f},{point[4]:.3f}']
        if not self._show_cal:
            quality = self._val.quality if self._val is not None and 'quality' in self._val else None
            lines.append('No validation data available' if quality is None else point_text(settings.text.eye_colors, quality[p]))
        text = self.ui.operator.text('\n'.join(lines), settings.text)
        return text, rects.grow((0, 0, *text.size), 10)

    def _draw_gaze(self):
        ui = self.ui
        settings = ui.settings.ui
        if ui.has_operator:
            draw_fix_points(ui.operator, ui.to_operator(self._corners), settings.operator.val.online_gaze)
        draw_fix_points(ui.participant, self._corners, settings.val.online_gaze)
        gaze = ui.tracker.buffer.peek_n('gaze', 1)
        if not len(gaze.system_time_stamp):
            return
        for k, (eye, use) in enumerate(zip(('left', 'right'), self._eyes)):
            point = gaze[eye].gaze_point
            if not use or not point.valid[-1]:
                continue
            pos = np.asarray(point.on_display_area[-1], np.float64) * ui.participant.size
            setup = settings.operator.val if ui.has_operator else settings.val
            ui.operator.discs([ui.to_operator(pos)], 20, setup.online_gaze.eye_colors[k])
            if ui.has_operator and self._gaze_to_all:
                ui.participant.discs([pos], 20, settings.val.online_gaze.eye_colors[k])

    # ---- input ----

    def _handle(self, events):
        """Returns a status if the screen should be closed."""
        menu, action, item = self._menu, 'none', None
        if events.clicked:
            action, item = menu.click(events.mouse)
            pressed = [name for name, b in self._b.items() if b.contains(events.mouse)] if action in ('none', 'closed') else []
        else:
            status = self.ui.shortcuts(events)
            if status is not None:
                return status
            if events.keys:
                action, item = menu.key(events.keys)
            pressed = [name for name, b in self._b.items() if b.is_pressed(events.keys) and self._can(name)
                       and (name == 'togg_gaze' or not events.shift)] if action == 'none' else []
        if action == 'chosen':
            menu.close()
            if self._choices[item] != self.number:
                self._switch_to(self._choices[item])
        elif pressed:
            self._sticky.clear()
            status = self._press(pressed[0], action, events.shift)
            if status is not None:
                return status
        if action not in ('chosen', 'handled'):
            self._hover(events)
        return None

    def _can(self, name):
        """Whether a button that may not be visible can be used with its key."""
        return {'selcal': len(self._choices) > 1, 'togg_cal': self._has_cal, 'togg_plot': self._has_val}.get(name, True)

    def _press(self, name, action, shift):
        status = {'recal': RESTART, 'reval': REVALIDATE, 'continue_': CONTINUE, 'setup': SETUP}.get(name)
        if name == 'selcal':
            if action != 'closed':      # else the menu was open, and this closed it
                self._menu.open()
        elif name == 'togg_gaze':
            self.show_gaze(self._gaze_start is None)
            self._gaze_to_all = shift
        elif name == 'togg_space':
            self._in_tracker_space = not self._in_tracker_space
            self._update()
        elif name == 'togg_cal':
            self._show_cal = not self._show_cal
            self._update()
        elif name == 'togg_plot':
            status = show_plots(self.ui, self._val)
        return status

    def _hover(self, events):
        """Show the quality for the point at the mouse. After a click on the point, it stays."""
        inside = np.flatnonzero(rects.inside(events.mouse, self._areas))
        point = int(inside[0]) if inside.size and not self._menu.is_open else None
        if point is not None and point not in self._info:
            self._info[point] = self._info_text(point)
        if events.clicked:
            if point is None:
                self._sticky.clear()
            else:
                self._sticky.add(point)
        self._info = {p: info for p, info in self._info.items() if p in self._sticky or p == point}
