"""What the operator sees and can do in the advanced calibration interface."""
import dataclasses
import math

import numpy as np

from ..calibration.advanced_state import CalStatus, PointStatus, point_ids
from ..calibration.records import EXIT
from ..eyes import eye_mask, get_eyes_to_use, snapshot_eyes
from ..quality import effective_frequency
from . import rects
from .button import Button, key_names, place_row
from .eye_images import EyeImages
from .gaze import draw_fix_points, draw_gaze
from .head import Head, ref_circle
from .menu import Menu
from .quality_text import HEADER, average_text, hex_color, menu_text, point_text
from .setup import EYES, reference_offset

HEAD_SIZE = .15         # radius of the head at the reference position, as fraction of the height of the screen
MIN_HEAD_AREA = 100     # pixels
HOVER_AREA = 80         # size of the area around a point in which the mouse shows information about it
_BLACK = (0, 0, 0, 255)
_POINT_STATUS = {
    PointStatus.FAILED: ((255, 0, 0, 255), 'collection failed'),
    PointStatus.NONE: ((200, 200, 200, 255), 'not collected'),
    PointStatus.COLLECTED: ((0, 255, 0, 255), 'collected successfully'),
    PointStatus.DISPLAYING: ((131, 177, 255, 255), 'being shown to subject'),
    PointStatus.COLLECTING: ((0, 0, 255, 255), 'data is being collected'),
    PointStatus.ENQUEUED: ((0, 255, 255, 255), 'enqueued to be shown to participant'),
    PointStatus.DISCARDING: ((188, 61, 18, 255), 'data is being discarded')}
_CAL_STATUS = {
    CalStatus.FAILED: ((255, 0, 0), 'calibration failed'),
    CalStatus.NONE: ((200, 200, 200), 'not calibrated'),
    CalStatus.CALIBRATED: ((0, 255, 0), 'calibration succeeded'),
    CalStatus.CALIBRATING: ((0, 255, 255), 'calibrating'),
    CalStatus.LOADING: ((0, 255, 255), 'loading calibration')}
# Where the head display can be grabbed to resize it: index in its rectangle of the vertical
# and horizontal edge that move, and the cursor
_GRIPS = [((0, 1), 'size_up_left'), ((2, 1), 'size_up_right'), ((0, 3), 'size_down_left'), ((2, 3), 'size_down_right'),
          ((None, 1), 'size_up'), ((None, 3), 'size_down'), ((0, None), 'size_left'), ((2, None), 'size_right')]
_WITH_SHIFT = {'escape', 's', 'd', 'o'}     # keys with a fixed function together with shift


class AdvancedScreen:
    """The interface of the operator, except for the point that is shown to the participant.

    In each frame, call :meth:`draw` and then :meth:`handle_input`. Call :meth:`update`
    when ``needs_update`` is set or the state has changes.
    """

    def __init__(self, ui, state, has_controller):
        self.needs_update = True
        self.show_plots = False         # the operator asked for the plots
        self.new_status = True          # the controller should provide its status, also if it did not change
        self._ui = ui
        self._state = state
        self._has_controller = has_controller       # per stage
        self._mouse = ui.input.mouse
        self._stage = None              # what is shown now
        settings, tracker, canvas = ui.settings, ui.tracker, ui.operator
        self._setup = setup = settings.ui.advcal
        self.has_images = tracker.buffer.has_stream('eye_image')
        self._can_change_eye = tracker.has_cap('CanDoMonocularCalibration')
        self._gaze_count = math.ceil(setup.gaze_history_duration * effective_frequency(settings))
        self._place_buttons()

        close_key = settings.ui.button.advcal.change_eye.accelerator, settings.ui.button.advcal.snapshot.accelerator
        self._eye_menu = Menu(canvas, setup.menu, 300, close_keys=close_key[0])
        if self._can_change_eye:
            self._eye_menu.set_items(['(1) both eyes', '(2) left eye', '(3) right eye'])
        self._snapshot_menu = Menu(canvas, setup.menu, 900, close_keys=close_key[1], last_item_keys=('equal', 'num_add'))
        self._menu = None               # the one that is open

        # Points on the screen of the operator, with their numbers
        scale = ui.screens.scale
        style = dataclasses.replace(setup.fix_point.text, size=_scaled(setup.fix_point.text.size, scale))
        offset = setup.fix_back_size * scale * 1.7 / 2 * math.sqrt(.5)
        self._points = {}
        for stage, points in state.points.items():
            pos = ui.to_operator(points.pix)
            self._points[stage] = pos, [canvas.text(str(k), style, x_align='left', y_align='top').move(x + offset, y + offset)
                                        for k, (x, y) in enumerate(pos.tolist(), 1)]
        self._click_areas = self._hover_areas = np.empty((0, 4))

        # Head
        self._show_head = setup.show_head
        self._head_to_all = setup.participant.show_head
        self._reference = (math.nan,) * 3 if setup.reference_pos is None else tuple(setup.reference_pos)
        size = ui.participant.size
        offset = reference_offset(self._reference, tracker.geom.display_area, size)
        track_box = tracker.geom.track_box if 'track_box' in tracker.geom else None
        self._participant_head = Head(ui.participant, setup.participant, HEAD_SIZE * size[1], reference_pos=self._reference,
                                      offset=offset, track_box=track_box, eye=tracker.calibration_eye)
        self._participant_reference = np.add(ui.participant.center, offset)
        self._head = Head(canvas, setup, 1, reference_pos=self._reference, track_box=track_box, eye=tracker.calibration_eye)
        self._head_text = None, None    # what it is made from, and the text
        center = canvas.center if setup.head_pos is None else np.multiply(setup.head_pos, canvas.size)
        self._place_head(rects.centered(np.multiply(canvas.size, setup.head_scale), center))
        self._drag = None               # while moving the head display: (position of the mouse, rectangle) at the start, grip

        # Eye images
        self._images = EyeImages(canvas, canvas.center[0], setup.eye_image_margin, tracker.eye_image_canvas_size, bottom=self._bottom)
        self._record_images = settings.advcal.do_record_eye_images
        self._images_start = None
        self._show_images = False
        if self.has_images and setup.show_eye_images:
            self._toggle_images()

        # Gaze
        self._show_gaze = setup.show_gaze
        self._gaze_to_all = False

        # Texts and lines, made when something changes
        self._lines = []
        self._average_text = self._cal_text = self._controller_text = None
        self._hover = None              # point at the mouse
        self._hover_text = None
        self._can_plot = False

    def _place_buttons(self):
        ui, canvas = self._ui, self._ui.operator
        settings = ui.settings.ui.button.advcal
        for name in ('togg_head', 'togg_gaze', 'calibrate'):
            if not _WITH_SHIFT.isdisjoint(key_names(getattr(settings, name))):
                raise ValueError(f"settings.ui.button.advcal.{name}.accelerator cannot be 'escape', 's', 'd' or 'o', as these have "
                                 'another function together with shift.')
        available = {'change_eye': self._can_change_eye, 'togg_eye_im': self.has_images, 'togg_auto': any(self._has_controller.values())}
        # In this order, the first one at the mouse counts
        self._b = b = {name: Button(canvas, getattr(settings, name), settings.text, settings.margins, available.get(name, True)) for name in
                       ('change_eye', 'togg_eye_im', 'calval', 'continue_', 'snapshot', 'togg_auto', 'togg_head', 'togg_gaze', 'togg_plot',
                        'calibrate', 'discard')}
        # Below
        self._bottom = place_row(list(b.values())[:6], canvas.size)
        width, height = canvas.size
        gap_x, gap_y = .04 * width, .012 * height
        # Left
        y = 5
        for name in ('calibrate', 'discard'):
            if b[name].visible:
                w, h = b[name].size
                b[name].rect = 5, y, 5 + w, y + h
                y += h + gap_y
        # On top, left and right of the quality of the validation
        left = (width - canvas.text(HEADER, self._setup.avg.text).size[0]) / 2
        middle = (left + max(b['calibrate'].size[0], b['discard'].size[0])) / 2
        for name, x in (('togg_head', middle), ('togg_gaze', width - middle)):
            w, h = b[name].size
            b[name].rect = x - w / 2, 5, x + w / 2, 5 + h
        w, h = b['togg_plot'].size
        if b['togg_gaze'].visible:
            # Next to the button for gaze, which moves if there is not enough space
            l, t, r, bottom = b['togg_gaze'].rect
            move = max(r + gap_x + w - width, 0)
            b['togg_gaze'].rect = l - move, t, r - move, bottom
            x = r - move + gap_x
        else:
            x = min(width - middle - w / 2, width - w)
        b['togg_plot'].rect = x, 5, x + w, 5 + h

    def close(self):
        """Stop what this started."""
        self._images.close()
        self._ui.input.set_cursor()

    # ---- changes ----

    def set_controller_status(self, text):
        """Text of the controller, None if there is no new one."""
        self.new_status = False
        if text is not None:
            self._controller_text = self._ui.operator.text(f'<u>Controller status<u>:\n{text}', self._setup.cal_state.text, _BLACK,
                                                           x_align='left', y_align='top') if text else None
            self.needs_update = True    # to put it in its place

    def update(self):
        """Prepare everything that does not change in each frame."""
        ui, state, b, canvas = self._ui, self._state, self._b, self._ui.operator
        changes = state.take_changes()
        self.needs_update = False
        if self._stage != state.stage:
            self._stage = state.stage
            self._show_stage()
        for head in (self._head, self._participant_head):
            head.set_eye(ui.tracker.calibration_eye)
        if 'lines' in changes:
            self._update_lines()

        visible = ui.settings.ui.button.advcal.togg_plot.visible
        b['togg_plot'].visible = visible and self._can_plot and not state.controller_active
        for name, action in (('change_eye', 'change_eye'), ('calval', 'toggle_stage'), ('continue_', 'continue'), ('snapshot', 'load'),
                             ('togg_plot', 'plot')):
            b[name].enabled = state.can(action)
        # Also when there is nothing to compute, as with shift it changes automatic calibration
        b['calibrate'].enabled = b['discard'].enabled = b['continue_'].enabled

        if 'status' in changes or self._cal_text is None:
            color, status = _CAL_STATUS[state.calibration_status]
            mode = 'calibrating' if self._stage == 'cal' else 'validating'
            points = ' '.join(map(str, sorted(state.used_calibration_points)))
            above = next((b[name].rect[3] + 10 for name in ('discard', 'calibrate') if b[name].visible), 0)
            text = f'<u>{mode}<u>\n<color={hex_color(color)}>{status}<color>\nactive cal based on:\npoints [{points}]'
            self._cal_text = canvas.text(text, self._setup.cal_state.text, _BLACK, x_align='left', y_align='top').move(5, above + 10)
        if self._controller_text is not None:
            self._controller_text.move(5, self._cal_text.rect[3] + 10)
        if self._hover is not None and (self._hover_text is None or 'points' in changes):
            self._hover_text = self._make_hover_text()

    def _show_stage(self):
        settings, stage = self._ui.settings.ui.button.advcal, self._stage
        self._b['togg_auto'].visible = settings.togg_auto.visible and self._has_controller[stage]
        for name in ('calibrate', 'discard'):
            self._b[name].visible = getattr(settings, name).visible and stage == 'cal'
        scale, pos = self._ui.screens.scale, self._points[stage][0]
        click, hover = self._setup.fix_back_size * scale * 1.5 / 2, HOVER_AREA * scale / 2
        self._click_areas, self._hover_areas = (np.concatenate([pos - half, pos + half], 1) for half in (click, hover))
        self._hover = None      # the points are others now
        self.new_status = True

    def _update_lines(self):
        """Lines from the points to the gaze that was used for them, and the quality of the validation."""
        ui, state = self._ui, self._state
        self._lines, self._average_text, self._can_plot = [], None, False
        if state.calibration_status == CalStatus.LOADING:
            return
        attempt = state.attempts[state.k_cal - 1]
        gaze = []       # point, index of the eye, and positions
        if self._stage == 'cal':
            result = attempt.cal[state.cal_action - 1].compute_result if state.cal_action else None
            if result is not None:
                for point, data in zip(point_ids(state.points['cal'].pos, result.points), result.points):
                    for e in np.flatnonzero(eye_mask(attempt.eye)):
                        samples = data.samples[('left', 'right')[e]]
                        used = np.array([v.lower() == 'validandused' for v in samples.validity], bool)
                        gaze.append((point, e, np.asarray(samples.position, float).reshape(2, -1).T[used]))
        else:
            val, _ = state.validation()
            if val is not None:
                for row, data in zip(np.atleast_2d(val.point_pos), val.gaze_data):
                    for e in np.flatnonzero(val.validated_eyes):
                        point = data[('left', 'right')[e]].gaze_point
                        valid = np.asarray(point.valid, bool)
                        self._can_plot |= bool(valid.any())
                        gaze.append((int(row[0]), e, np.asarray(point.on_display_area, float)[valid]))
                setup = self._setup.avg.text
                text = ui.operator.text(average_text(attempt.eye, setup.eye_colors, val), setup, y_align='top', v_spacing=setup.v_spacing)
                self._average_text = text.move(ui.operator.center[0], .02 * ui.operator.size[1])
        for e, color in enumerate(self._setup.eye_colors):
            lines = [np.empty((0, 2, 2))]
            for point, eye, pos in gaze:
                if eye == e:
                    end = ui.to_operator(pos * ui.participant.size)
                    lines.append(np.stack([np.broadcast_to(self._points[self._stage][0][point - 1], end.shape), end], 1))
            self._lines.append((np.concatenate(lines), color))

    def _make_hover_text(self):
        """Status and quality of the point at the mouse, with the rectangle of the text."""
        setup, state, point = self._setup.hover, self._state, self._hover
        color, status = _POINT_STATUS[state.display_status()[point - 1]]
        text = f'status: <color={hex_color(color)}>{status}<color>'
        val = state.validation()[0] if self._stage == 'val' else None
        if val is not None and 'quality' in val:
            row = np.flatnonzero(np.atleast_2d(val.point_pos)[:, 0] == point)
            if row.size:
                text += '\n' + point_text(setup.text.eye_colors, val.quality[int(row[0])])
        text = self._ui.operator.text(text, setup.text)
        return text, rects.size(rects.grow((0, 0, *text.size), 10))

    def _toggle_images(self):
        buffer = self._ui.tracker.buffer
        self._show_images = not self._show_images
        if not self._show_images:
            self._images.close()
        if self._record_images:
            return      # recording goes on in any case
        if self._show_images:
            self._images_start = buffer.system_timestamp
            buffer.start('eye_image')
        else:
            buffer.stop('eye_image')
            buffer.clear_time_range('eye_image', self._images_start)

    # ---- drawing ----

    def draw(self, draw_controller):
        """Draw one frame. ``draw_controller`` lets a controller draw, below the points."""
        ui, state, setup, canvas, mouse = self._ui, self._state, self._setup, self._ui.operator, self._mouse
        buffer, scale = ui.tracker.buffer, ui.screens.scale
        ui.fill(ui.display.bg_color, setup.bg_color)
        gaze = buffer.peek_n('gaze', self._gaze_count if self._show_gaze else 1)
        for text in (self._average_text, self._cal_text, self._controller_text):
            if text is not None:
                text.draw()
        on = {'change_eye': self._eye_menu.is_open, 'togg_eye_im': self._show_images, 'snapshot': self._snapshot_menu.is_open,
              'togg_auto': state.controller_active, 'togg_head': self._show_head, 'togg_gaze': self._show_gaze,
              'calibrate': state.auto_calibrate}
        for name, button in self._b.items():
            button.draw(mouse, on.get(name, False))
        if self._show_images:
            # Images that are being recorded stay in the buffer. The last 8 have at least one for each camera and part
            self._images.update(buffer.peek_n('eye_image', 8) if self._record_images else
                                buffer.consume_time_range('eye_image', self._images_start))
            self._images.draw(gaze)
        draw_controller()

        positions, numbers = self._points[state.stage]
        canvas.discs(positions, setup.fix_back_size * scale * 1.5, [_POINT_STATUS[s][0] for s in state.display_status()]
                     if len(positions) else _BLACK)
        draw_fix_points(canvas, positions, setup, scale)
        for text in numbers:
            text.draw()
        for lines, color in self._lines:
            canvas.lines(lines, 1, color)
        if self._show_head:
            self._draw_head(gaze)
        if self._show_gaze:
            self._draw_gaze(gaze)
        if self._hover is not None and self._hover_text is not None:
            # Next to the mouse, but on the screen
            text, (w, h) = self._hover_text
            x, y = min(mouse[0], canvas.size[0] - w), min(mouse[1], canvas.size[1] - h)
            canvas.rects((x, y, x + w, y + h), setup.hover.bg_color)
            text.center_on(x + w / 2, y + h / 2).draw()
        if self._menu is not None:
            self._menu.draw(state.can('load'))

    def _draw_head(self, gaze):
        ui, setup, canvas, head = self._ui, self._setup, self._ui.operator, self._head
        guide = ui.tracker.buffer.peek_n('positioning', 1)
        head.update(gaze, guide)
        canvas.rects(self._head_rect, setup.hover.bg_color)
        ref_circle(canvas, self._head_reference, self._head_radius, setup.ref_circle_clr, 5 * self._head_scale)
        head.draw()
        style = setup.instruct
        string = style.str_fun(head.x, head.y, head.distance, *self._reference)
        if string:
            made_from = string, _scaled(style.size, self._head_scale)
            if self._head_text[0] != made_from:
                self._head_text = made_from, canvas.text(string, dataclasses.replace(style, size=made_from[1]), x_layout='center',
                                                         y_align='top', v_spacing=style.v_spacing)
            left, top, right, bottom = self._head_rect
            self._head_text[1].move((left + right) / 2, top + .03 * (bottom - top)).draw()
        if self._head_to_all:
            head = self._participant_head
            head.update(gaze, guide)
            ref_circle(ui.participant, self._participant_reference, HEAD_SIZE * ui.participant.size[1], setup.participant.ref_circle_clr)
            head.draw()

    def _draw_gaze(self, gaze):
        ui, setup = self._ui, self._setup
        eyes = eye_mask(ui.tracker.calibration_eye)
        if self._stage == 'val':
            eyes = eyes & get_eyes_to_use(ui.tracker)
        colors = setup.online_gaze.eye_colors
        size = np.array(ui.participant.size)
        draw_gaze(ui.operator, gaze, setup.gaze_history_duration, [c if use else None for c, use in zip(colors, eyes)], size,
                  ui.screens.scale, ui.screens.offset)
        if self._gaze_to_all and len(gaze.system_time_stamp):
            for eye, color, use in zip(('left', 'right'), colors, eyes):
                point = gaze[eye].gaze_point
                if use and point.valid[-1]:
                    ui.participant.discs([point.on_display_area[-1] * size], 20, color)

    # ---- input ----

    def handle_input(self):
        """Handle the mouse and keyboard. What concerns the calibration goes to the state, which refuses what is not possible now."""
        ui, state = self._ui, self._state
        events = ui.input.read()
        self._mouse = mouse = events.mouse
        dragging = self._drag is not None
        if dragging:
            start, rect, grip = self._drag
            self._place_head(rects.offset(rect, mouse[0] - start[0], mouse[1] - start[1]) if grip is None else
                             resized(rect, grip, mouse, events.shift))
        self._update_cursor()

        if dragging and events.released:
            self._drag = None
        elif events.clicked:
            self.needs_update = True
            self._click(events.shift)
            if events.released:     # already, so there is nothing to drag
                self._drag = None
        elif events.keys:
            self.needs_update = True
            status = ui.shortcuts(events)
            if status is not None:
                state.perform('abort' if status == EXIT else 'skip')
            for key in events.keys:
                if state.finished is None and not (events.shift and key in _WITH_SHIFT):
                    self._key(key, events.shift)

        inside = np.flatnonzero(rects.inside(mouse, self._hover_areas))
        hover = int(inside[0]) + 1 if inside.size and self._menu is None else None
        if hover != self._hover:
            self._hover, self._hover_text = hover, None
            self.needs_update = True

    def _update_cursor(self):
        cursor = None
        on_head = np.flatnonzero(rects.inside(self._mouse, self._grip_areas()))
        if on_head.size:
            if on_head[0] < len(_GRIPS):
                cursor = _GRIPS[on_head[0]][1]
        elif rects.inside(self._mouse, self._menu.rects).any() if self._menu is not None else (
                any(b.enabled and b.contains(self._mouse) for b in self._b.values()) or rects.inside(self._mouse, self._click_areas).any()):
            cursor = 'hand'
        self._ui.input.set_cursor(cursor)

    def _click(self, shift):
        mouse = self._mouse
        closed = None       # menu that is closed by this click. The button that opens it should not open it again
        if self._menu is not None:
            closed = self._menu
            if self._use_menu(*self._menu.click(mouse)) != 'closed':
                return
        on_head = np.flatnonzero(rects.inside(mouse, self._grip_areas()))
        button = next((name for name, b in self._b.items() if b.contains(mouse)), None)
        point = np.flatnonzero(rects.inside(mouse, self._click_areas))
        if on_head.size:
            # Move it, or resize it if the mouse is only on the edge
            grip = None if on_head[-1] == len(_GRIPS) else _GRIPS[on_head[0]][0]
            self._drag = mouse, self._head_rect, grip
        elif button is not None:
            self._press(button, shift, closed)
        elif point.size:
            self._state.perform('discard' if shift else 'collect', int(point[0]) + 1)

    def _key(self, key, shift):
        state = self._state
        digit = key.removeprefix('num_')
        if self._menu is not None:
            self._use_menu(*self._menu.key([key]))
        elif key == 'escape':
            if self._drag is not None:
                self._place_head(self._drag[1])
                self._drag = None
            else:
                state.perform('cancel_collect')
        elif len(digit) == 1 and digit in '123456789':
            if int(digit) <= len(self._click_areas):
                state.perform('discard' if shift else 'collect', int(digit))
        else:
            for name, button in self._b.items():
                usable = {'change_eye': self._can_change_eye, 'togg_eye_im': self.has_images,
                          'togg_auto': self._has_controller[state.stage],
                          'calibrate': state.stage == 'cal', 'discard': state.stage == 'cal'}.get(name, True)
                if button.is_pressed([key]) and usable and (not shift or name in ('togg_head', 'togg_gaze', 'togg_auto', 'calibrate')):
                    self._press(name, shift)
                    break

    def _press(self, button, shift, closed_menu=None):
        """Do what a button is for."""
        state = self._state
        if button == 'change_eye':
            if closed_menu is not self._eye_menu and state.can('change_eye'):
                self._eye_menu.active = EYES.index(state.eye)
                self._open(self._eye_menu)
        elif button == 'snapshot':
            if closed_menu is not self._snapshot_menu and state.can('load'):
                self._fill_snapshot_menu()
                self._open(self._snapshot_menu)
        elif button == 'togg_eye_im':
            self._toggle_images()
        elif button == 'togg_head':
            self._show_head, self._head_to_all = not self._show_head, shift
        elif button == 'togg_gaze':
            self._show_gaze, self._gaze_to_all = not self._show_gaze, shift
        elif button == 'togg_plot':
            self.show_plots = self._can_plot and state.can('plot')
        else:
            state.perform({'calval': 'toggle_stage', 'continue_': 'continue', 'togg_auto': 'toggle_controller', 'discard': 'clear',
                           'calibrate': 'toggle_auto_calibrate' if shift else 'compute'}[button])

    # ---- menus ----

    def _open(self, menu):
        menu.open()
        self._menu = menu

    def _use_menu(self, action, item):
        """Do what was chosen in the menu. If that is not possible now, the menu stays open. Returns the action."""
        state, menu = self._state, self._menu
        if action == 'chosen':
            if menu is self._eye_menu:
                if EYES[item] == state.eye or state.perform('change_eye', eye=EYES[item]):
                    menu.close()
            elif item == len(state.snapshots):
                # Then the menu also stays open, and has a new item
                state.perform('save_snapshot')
                self._fill_snapshot_menu()
            elif item == state.current_snapshot() or state.perform('load', row=item):
                menu.close()
        if not menu.is_open:
            self._menu = None
        return action

    def _fill_snapshot_menu(self):
        state, setup = self._state, self._setup.menu.text
        items = []
        for k, (number, which_cal, cals) in enumerate(state.snapshots, 1):
            attempt = state.attempts[number - 1]
            eyes = snapshot_eyes(cals[-1]) if which_cal else None
            eyes = eye_mask(attempt.eye) if eyes is None else eyes
            names = '+'.join(f'<color={hex_color(c)}>{name}<color>' for name, c, use in zip('LR', setup.eye_colors, eyes) if use)
            points = point_ids(state.points['cal'].pos, cals[-1].compute_result.points) if which_cal else []
            val, _ = state.validation(number, which_cal)
            quality = menu_text(attempt.eye, setup.eye_colors, val) if val is not None and 'acc_1d' in val else 'no validation available'
            items.append(f'({k}): {names}, cal points: [{" ".join(map(str, sorted(points)))}], {quality}')
        self._snapshot_menu.set_items([*items, '(+): add snapshot'], state.current_snapshot())

    # ---- head display ----

    def _place_head(self, rect):
        """Put the head display in a rectangle. The head keeps its proportions."""
        size = np.array(self._ui.operator.size)
        self._head_rect = rect
        self._head_scale = scale = min(np.array(rects.size(rect)) / size)
        self._head_radius = HEAD_SIZE * size[1] * scale
        self._head_reference = np.array(rects.center(rect))
        self._head.place(self._head_radius, size * scale, self._head_reference - size * scale / 2, scale)

    def _grip_areas(self):
        """Where the head display can be grabbed: for each of the grips, and to move it."""
        if not self._show_head:
            return np.empty((0, 4))
        outer, inner = rects.grow(self._head_rect, 3), rects.grow(self._head_rect, -3)
        x = {0: (outer[0], inner[0]), 2: (inner[2], outer[2]), None: (inner[0], inner[2])}
        y = {1: (outer[1], inner[1]), 3: (inner[3], outer[3]), None: (inner[1], inner[3])}
        return [(x[h][0], y[v][0], x[h][1], y[v][1]) for (h, v), _ in _GRIPS] + [inner]


def resized(rect, grip, mouse, keep_ratio=False):
    """Move the edges of a rectangle that belong to a grip to the mouse. ``keep_ratio`` is for the corners."""
    original = rects.size(rect)
    sizes = {}
    for axis, edge in enumerate(grip):
        if edge is not None:
            sign = 1 if edge > 1 else -1
            sizes[axis] = max((mouse[axis] - rect[(edge + 2) % 4]) * sign, MIN_HEAD_AREA)
    if keep_ratio and len(sizes) == 2:
        factor = max(sizes[axis] / original[axis] for axis in sizes)
        sizes = {axis: original[axis] * factor for axis in sizes}
    out = list(rect)
    for axis, size in sizes.items():
        edge = grip[axis]
        out[edge] = rect[(edge + 2) % 4] + size * (1 if edge > 1 else -1)
    return tuple(out)


def _scaled(size, scale):
    """Size for text, that can still be drawn."""
    return max(round(size * scale), 4)
