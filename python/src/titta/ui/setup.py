"""The screen for positioning the participant."""
import math

import numpy as np

from ..calibration.records import CONTINUE, RESULTS, eye_label
from .button import Button, place_row
from .eye_images import EyeImages
from .gaze import draw_fix_points
from .head import Head, ref_circle
from .menu import Menu

EYES = ('both', 'left', 'right')
HIDE_AFTER = 200000     # us without a position, after which the head display is hidden if there are eye images


def show_setup(ui, has_results):
    """Show the head of the participant like a mirror. The two circles overlap if the position is right.

    Pitch of the head is not shown, as that cannot be known from the positions of the eyes.
    ``has_results`` tells whether there are validated calibrations to go back to.

    Returns whether to continue (1), skip (2), show previous results (-4) or stop (-5), and
    whether changing the eye removed the calibration that was active.
    """
    tracker, buffer = ui.tracker, ui.tracker.buffer
    start = tracker.send_message(f'START SETUP ({eye_label(tracker.calibration_eye)})')
    buffer.start('gaze')
    buffer.start('positioning')
    screen = _Setup(ui, has_results)
    try:
        ui.screens.show_cursor()
        status = screen.run()
    finally:
        screen.close()
        ui.input.set_cursor()
        ui.screens.show_cursor(False)
    buffer.stop('positioning')
    buffer.stop('gaze')
    tracker.send_message(f'STOP SETUP ({eye_label(tracker.calibration_eye)})')
    buffer.clear_time_range('gaze', start)
    buffer.clear('positioning')     # it has no timestamps
    if screen.has_images:
        buffer.stop('eye_image')
        buffer.clear_time_range('eye_image', start)
    return status, screen.calibration_lost


class _Setup:
    def __init__(self, ui, has_results):
        self.ui = ui
        self.calibration_lost = False
        self.has_images = ui.tracker.buffer.has_stream('eye_image')
        self._has_results = has_results
        self._can_change_eye = ui.tracker.has_cap('CanDoMonocularCalibration')
        settings, canvas = ui.settings, ui.operator
        setup = settings.ui.setup
        self._reference = (math.nan,) * 3 if setup.reference_pos is None else tuple(setup.reference_pos)

        b, margins = settings.ui.button.setup, settings.ui.button.margins
        self._change_eye = Button(canvas, b.changeeye, b.text, margins, self._can_change_eye)
        self._toggle_images = Button(canvas, b.togg_eye_im, b.text, margins, self.has_images)
        self._calibrate = Button(canvas, b.cal, b.text, margins)
        self._previous = Button(canvas, b.prevcal, b.text, margins, has_results)
        self._buttons = [self._change_eye, self._toggle_images, self._calibrate, self._previous]
        bottom = place_row(self._buttons, canvas.size)

        self._menu = Menu(canvas, setup.menu, 300, close_keys=b.changeeye.accelerator)
        if self._can_change_eye:
            self._menu.set_items(['(1) both eyes', '(2) left eye', '(3) right eye'], EYES.index(ui.tracker.calibration_eye))

        margin = settings.ui.operator.setup.eye_image_margin if ui.has_operator else setup.eye_image_margin
        self._images = EyeImages(canvas, canvas.center[0], margin, ui.tracker.eye_image_canvas_size, bottom=bottom)
        self._images_start = None       # when recording of eye images started, None if they are not shown
        self._heads = [_HeadDisplay(ui, ui.participant, setup, self._reference, True)]
        if ui.has_operator:
            self._heads.append(_HeadDisplay(ui, canvas, settings.ui.operator.setup, self._reference, False))
        self._position_time = 0         # last time at which the position of the head was known
        self._corners = corners(ui.participant.size)

    def close(self):
        self._images.close()

    def _show_images(self, show):
        buffer = self.ui.tracker.buffer
        if show:
            self._images_start = buffer.system_timestamp
            buffer.start('eye_image')
        else:
            buffer.stop('eye_image')
            buffer.clear_time_range('eye_image', self._images_start)
            self._images_start = None

    def run(self):
        ui = self.ui
        if self.has_images and ui.has_operator:
            self._show_images(True)
        ui.input.reset()
        mouse = ui.input.mouse
        while True:
            self._draw(mouse)
            ui.flip()
            events = ui.input.read()
            mouse = events.mouse
            status = self._handle(events)
            if status is not None:
                return status
            ui.update_cursor(mouse, self._menu.rects if self._menu.is_open else [b.rect for b in self._buttons])

    # ---- drawing ----

    def _draw(self, mouse):
        ui, settings, buffer = self.ui, self.ui.settings, self.ui.tracker.buffer
        setup = settings.ui.setup
        ui.fill(setup.bg_color, settings.ui.operator.setup.bg_color)
        gaze, guide = buffer.peek_n('gaze', 1), buffer.peek_n('positioning', 1)
        for head in self._heads:
            head.update(gaze, guide)
        head = self._heads[0].head
        time = int(gaze.system_time_stamp[-1]) if len(gaze.system_time_stamp) else None
        if not math.isnan(head.distance):
            self._position_time = time

        images = self._images_start is not None
        if images:
            self._images.update(buffer.consume_time_range('eye_image', self._images_start))
            self._images.draw(gaze)
        # Hide the head display when only the eye images are useful, but do not let it flicker when data are missing briefly
        hide = images and head.pos is None and time is not None and time - self._position_time > HIDE_AFTER
        for display in self._heads:
            display.draw(hide and display is self._heads[0])

        self._change_eye.draw(mouse, self._menu.is_open)
        self._toggle_images.draw(mouse, images)
        self._calibrate.draw(mouse)
        self._previous.draw(mouse)
        if setup.show_fix_points:
            draw_fix_points(ui.participant, self._corners, setup)
        self._menu.draw()

    # ---- input ----

    def _handle(self, events):
        """Returns a status if the screen should be closed."""
        ui, menu = self.ui, self._menu
        if events.clicked:
            action, item = menu.click(events.mouse)
            pressed = [b.contains(events.mouse) for b in self._buttons]
        else:
            status = ui.shortcuts(events)
            if status is not None:
                return status
            action, item = menu.key(events.keys) if events.keys else ('none', None)
            pressed = [b.accelerator in events.keys for b in self._buttons]
        if action == 'chosen':
            menu.close()
            self._set_eye(EYES[item])
        elif action == 'none' or action == 'closed' and events.clicked:     # then the click was not in the menu
            change_eye, toggle_images, calibrate, previous = pressed
            if change_eye and self._can_change_eye:
                if action == 'none':    # else the menu was open, and is now closed
                    menu.open()
            elif toggle_images and self.has_images:
                self._show_images(self._images_start is None)
            elif calibrate:
                return CONTINUE
            elif previous and self._has_results:
                return RESULTS
        return None

    def _set_eye(self, eye):
        if self.ui.actions.switch_eye(eye):
            self.calibration_lost = True
        self._menu.active = EYES.index(eye)
        for display in self._heads:
            display.head.set_eye(eye)


class _HeadDisplay:
    """The head, the circle that it should be on, and the instruction above it."""

    def __init__(self, ui, canvas, setup, reference, is_participant):
        self._canvas = canvas
        self._setup = setup
        self._reference = reference
        self._radius = .15 * ui.participant.size[1]
        offset = reference_offset(reference, ui.tracker.geom.display_area, canvas.size) if is_participant else (0, 0)
        self._place = np.add(canvas.center, offset)
        self.head = Head(canvas, setup, self._radius, reference_pos=reference, offset=offset,
                         track_box=ui.tracker.geom.track_box if 'track_box' in ui.tracker.geom else None,
                         eye=ui.tracker.calibration_eye)
        self._string = self._text = None

    def update(self, gaze, guide):
        self.head.update(gaze, guide)

    def draw(self, hide):
        setup, head, canvas = self._setup, self.head, self._canvas
        if setup.show_instruction and not hide:
            string = setup.instruct.str_fun(head.x, head.y, head.distance, *self._reference)
            if string:
                if string != self._string:
                    self._string = string
                    self._text = canvas.text(string, setup.instruct, x_layout='center', y_align='top',
                                             v_spacing=setup.instruct.v_spacing).move(canvas.center[0], .05 * canvas.size[1])
                self._text.draw()
        if setup.show_head:
            if not hide:
                ref_circle(canvas, self._place, self._radius, setup.ref_circle_clr)
            head.draw()


def reference_offset(reference, display_area, size):
    """Where on the screen the reference position is, in pixels from the centre."""
    if math.isnan(reference[0]) or not any(reference[:2]):
        return 0, 0
    pixels_per_cm = (size[0] / display_area.width + size[1] / display_area.height) / 2 * 10
    return reference[0] * pixels_per_cm, -reference[1] * pixels_per_cm      # up is positive for the eye tracker


def corners(size):
    """Positions for fixation points in the corners of a screen."""
    return np.array([(.05, .05), (.05, .95), (.95, .95), (.95, .05)]) * size
