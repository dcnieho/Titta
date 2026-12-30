"""Settings and their defaults. See the comments below for what each setting does.

Names are those of MATLAB in snake case. Colours are 0 to 255: one number for
grey, or (red, green, blue), optionally followed by the opacity. Settings called
``eye_colors`` hold a colour for the left and one for the right eye, such as (0, 255).
Those of buttons can hold up to three: normally, with the mouse on it, and switched on.
Three plain numbers are one colour there, so write three greys as ((0,), (100,), (200,)).
"""
from __future__ import annotations

import copy
import dataclasses
import difflib
import math
import numbers
import os
from dataclasses import dataclass
from typing import Any, Callable

import numpy as np

from .quality import get_cal_val_points, number
from .struct import get, same

SANS_FONT = 'Segoe UI' if os.name == 'nt' else 'Liberation Sans'
MONO_FONT = 'Consolas' if os.name == 'nt' else 'Liberation Mono'

EYE_COLORS = ((255, 127, 0), (0, 95, 191))
RED = (255, 0, 0)
YELLOW = (255, 255, 0)
# Colours of buttons: normally, with the mouse on them, and switched on
_BUTTONS = {
    'toggle': {'fill_color': ((199, 221, 255), (219, 233, 255), (17, 108, 248)),    # switches something on and off
               'edge_color': ((0, 0, 0), (5, 75, 181), (219, 233, 255)),
               'text_color': ((5, 75, 181), (5, 75, 181), (219, 233, 255))},
    'go': {'fill_color': ((84, 185, 72), (91, 194, 78), (92, 201, 79)),             # continue, calibrate
           'edge_color': ((0, 0, 0), (237, 255, 235), (237, 255, 235)),
           'text_color': ((214, 255, 209), (237, 255, 235), (237, 255, 235))},
    'back': {'fill_color': ((255, 209, 207), (255, 231, 229), (255, 60, 48)),       # do something again, go back
             'edge_color': ((0, 0, 0), (238, 62, 52), (255, 231, 229)),
             'text_color': ((238, 62, 52), (238, 62, 52), (255, 231, 229))},
    'option': {'fill_color': ((255, 225, 199), (255, 236, 219), (255, 147, 56)),    # menus and other choices
               'edge_color': ((0, 0, 0), (255, 116, 0), (255, 236, 219)),
               'text_color': ((255, 116, 0), (255, 116, 0), (255, 236, 219))},
}


class Group:
    """Base class. Assigning to a setting that does not exist is an error."""

    _frozen = False

    def __setattr__(self, name, value):
        fields = self.__dataclass_fields__
        if self._frozen:
            raise AttributeError('These are the settings in use. To change them, change what tracker.get_options() '
                                 'returns, and pass that to tracker.set_options().')
        if name not in fields:
            hint = difflib.get_close_matches(name, fields, 1)
            raise AttributeError(f"There is no setting '{name}'." + (f" Did you mean '{hint[0]}'?" if hint else
                                                                     f" The settings here are: {', '.join(fields)}."))
        object.__setattr__(self, name, value)

    def __eq__(self, other):
        return type(self) is type(other) and all(
            a == b if isinstance(a, Group) or callable(a) else same(a, b)
            for a, b in ((getattr(self, k), getattr(other, k)) for k in self.__dataclass_fields__))

    __hash__ = None

    def copy(self):
        """An independent copy. Functions and display objects are shared, not copied."""
        def value(v):
            return v.copy() if isinstance(v, Group) else v if callable(v) else copy.deepcopy(v)
        return type(self)(**{k: value(getattr(self, k)) for k in self.__dataclass_fields__})

    def freeze(self):
        """Make later assignments an error. A copy can be changed again."""
        for name in self.__dataclass_fields__:
            value = getattr(self, name)
            if isinstance(value, Group):
                value.freeze()
            elif isinstance(value, np.ndarray):
                value.setflags(write=False)
        object.__setattr__(self, '_frozen', True)
        return self


group = dataclass(eq=False)


def new(kind, *args, **values):
    """Default of a setting that is a group or an array."""
    return dataclasses.field(default_factory=lambda: kind(*args, **values))


def button(accelerator, string, kind, visible=True):
    return new(Button, accelerator, visible, string, **_BUTTONS[kind])


# ---- shared groups ----

@group
class Button(Group):
    accelerator: Any            # key that does the same as clicking the button, or a list of keys. Names are those of PsychoPy
    visible: bool
    string: str                 # can contain formatting, such as <i>italic<i>
    fill_color: Any
    edge_color: Any
    text_color: Any


@group
class TextStyle(Group):
    font: str = SANS_FONT
    size: float = 24
    style: int = 0              # add up: 1 bold, 2 italic, 4 underline


@group
class Text(TextStyle):
    color: Any = 0


@group
class EyeText(Text):
    font: str = MONO_FONT
    eye_colors: Any = EYE_COLORS


@group
class AverageText(EyeText):
    v_spacing: float = 1


@group
class LabelText(Text):
    pad: float = 10


@group
class Instruction(Text):
    v_spacing: float = 1
    # Called with the average eye position and the reference position in cm: (x, y, z, ref_x, ref_y, ref_z)
    str_fun: Callable = None


@group
class Average(Group):
    text: AverageText = new(AverageText)


@group
class Hover(Group):
    bg_color: Any = 110
    text: EyeText = new(EyeText, size=20)


@group
class Menu(Group):
    bg_color: Any = 110
    item_color: Any = 140
    item_color_active: Any = 180
    text: Text = new(Text)


@group
class FixationPoint(Group):
    fix_back_size: float = 20
    fix_front_size: float = 5
    fix_back_color: Any = 0
    fix_front_color: Any = 255


@group
class OnlineGaze(FixationPoint):
    eye_colors: Any = EYE_COLORS


@group
class EyeColors(Group):
    eye_colors: Any = EYE_COLORS


@group
class HeadDisplay(Group):
    show_head: bool = True
    ref_circle_clr: Any = (0, 0, 255)
    head_circle_edge_clr: Any = YELLOW
    head_circle_fill_clr: Any = (*YELLOW, .3 * 255)
    head_circle_edge_width: float = 5
    show_yaw: bool = True
    show_eyes: bool = True
    eye_clr: Any = 255
    eye_clr_pos_missing: Any = (255, 166, 166)
    eye_border_clr: Any = 0
    eye_border_width: float = 1
    show_eye_lids: bool = True
    eye_lid_clr: Any = (210, 210, 0)
    show_pupils: bool = True
    pupil_clr: Any = 0
    cross_clr: Any = RED


# ---- plot of validation data ----

@group
class Line(Group):
    color: Any = 0
    width: float = 3


@group
class StippledLine(Line):
    color: Any = 150
    width: float = 1
    stipple: tuple = (6, 4)     # length of the lines and of the gaps, in pixels


@group
class AxisLabels(Group):
    x: str = 'time (s)'
    offset: tuple = ('horizontal offset (\N{DEGREE SIGN})', 'vertical offset (\N{DEGREE SIGN})', 'pupil size (mm)',
                     'eye openness (mm)')
    full: tuple = (r'horizontal\ngaze position (px)', r'vertical\ngaze position (px)', 'pupil size (mm)', 'eye openness (mm)')


@group
class Axes(Group):
    bg_color: Any = 255
    line_color: Any = 0
    line_width: float = 1
    tick_length: float = .01    # fraction of the height of the screen
    highlight_color: Any = (*RED, 50)
    axis_lbls: AxisLabels = new(AxisLabels)
    axis_lbl: LabelText = new(LabelText, size=22)
    tick_lbl: LabelText = new(LabelText, size=18, pad=7)
    val_lbl: LabelText = new(LabelText, size=22, style=1, pad=5)


@group
class PlotButtons(Group):
    exit: Button = button('escape', 'return (<i>esc<i>)', 'option')
    val_sel: Button = button('c', 'show context (<i>c<i>)', 'toggle')


@group
class Plot(Group):
    bg_color: Any = 180
    eye_colors: Any = EYE_COLORS
    line_width: float = 2
    scr_margins: tuple = (.01, .02, .09, .06)   # left, right, top and bottom, as a fraction of the screen
    panel_pad: float = .02                      # fraction of the screen
    dot_pos_line: Line = new(Line)
    reference_line: StippledLine = new(StippledLine)
    ax: Axes = new(Axes)
    but: PlotButtons = new(PlotButtons)


# ---- screens of the standard calibration ----

def _participant_instruction(x, y, z, ref_x, ref_y, ref_z):
    return f'Position yourself such that the two circles overlap.\nDistance: {z:.0f} cm'


def _operator_instruction(x, y, z, ref_x, ref_y, ref_z):
    return 'Position:\n' + _position_text('should be', (x, y, z), (ref_x, ref_y, ref_z))


def _advanced_instruction(x, y, z, ref_x, ref_y, ref_z):
    return _position_text('target', (x, y, z), (ref_x, ref_y, ref_z))


def _position_text(label, position, reference):
    """The reference is NaN if none is set, and is then left out."""
    return '\n'.join(f"{name}: {number(p, '.1f')} cm" + ('' if math.isnan(r) else f', {label}: {r:.1f} cm')
                     for name, p, r in zip(('X', 'Y', 'Distance'), position, reference))


@group
class SetupScreen(HeadDisplay, FixationPoint):
    """Head positioning, as the participant sees it."""
    # (x, y, z) in cm, where x and y are relative to the center of the screen. None: the
    # position that the eye tracker advises.
    reference_pos: Any = None
    bg_color: Any = 127
    show_instruction: bool = True
    show_fix_points: bool = True    # points in the corners of the screen
    eye_image_margin: float = 20    # distance between the eye images
    instruct: Instruction = new(Instruction, v_spacing=1.5, str_fun=_participant_instruction)
    menu: Menu = new(Menu)


@group
class OperatorSetupScreen(HeadDisplay):
    bg_color: Any = 127
    show_instruction: bool = True
    eye_image_margin: float = 50
    instruct: Instruction = new(Instruction, v_spacing=1.5, str_fun=_operator_instruction)


@group
class ErrorMessage(Text):
    string: str = r'Calibration failed\nPress any key to continue'
    size: float = 36
    color: Any = (150, 0, 0)
    style: int = 1
    wrap_at: int = 62


@group
class WaitMessage(Text):
    string: str = 'Please wait...'  # for the participant, while the operator looks at the results
    size: float = 28


@group
class CalibrationScreen(Group):
    # On the screen of the operator if there is one
    err_msg: ErrorMessage = new(ErrorMessage)


@group
class OperatorCalibrationScreen(FixationPoint):
    bg_color: Any = 127
    eye_colors: Any = EYE_COLORS


@group
class OperatorValidationScreen(FixationPoint):
    eye_colors: Any = EYE_COLORS
    bg_color: Any = 127
    online_gaze: OnlineGaze = new(OnlineGaze)


@group
class ValidationMenu(Menu):
    text: EyeText = new(EyeText, font=SANS_FONT)


@group
class ValidationScreen(OperatorValidationScreen):
    avg: Average = new(Average)
    wait_msg: WaitMessage = new(WaitMessage)
    hover: Hover = new(Hover)
    menu: ValidationMenu = new(ValidationMenu)


@group
class OperatorScreens(Group):
    setup: OperatorSetupScreen = new(OperatorSetupScreen)
    cal: OperatorCalibrationScreen = new(OperatorCalibrationScreen)
    val: OperatorValidationScreen = new(OperatorValidationScreen)
    gaze_history_duration: float = .5       # s


@group
class SetupButtons(Group):
    text: TextStyle = new(TextStyle)
    togg_eye_im: Button = button('e', 'eye images (<i>e<i>)', 'toggle')
    cal: Button = button('space', 'calibrate (<i>spacebar<i>)', 'go')
    prevcal: Button = button('p', 'previous calibrations (<i>p<i>)', 'option')
    changeeye: Button = button('c', 'change eye (<i>c<i>)', 'option', False)


@group
class ValidationButtons(Group):
    text: TextStyle = new(TextStyle)
    recal: Button = button('escape', 'recalibrate (<i>esc<i>)', 'back')
    reval: Button = button('v', 'revalidate (<i>v<i>)', 'back')
    continue_: Button = button('space', 'continue (<i>spacebar<i>)', 'go')
    selcal: Button = button('c', 'select other cal (<i>c<i>)', 'option')
    setup: Button = button('s', 'setup (<i>s<i>)', 'back')
    togg_gaze: Button = button('g', 'show gaze (<i>g<i>)', 'toggle')
    togg_cal: Button = button('t', 'show cal (<i>t<i>)', 'toggle', False)
    togg_space: Button = button('x', 'tracker space (<i>x<i>)', 'toggle')
    togg_plot: Button = button('p', 'show plot (<i>p<i>)', 'toggle')


# ---- screens of the advanced calibration ----

@group
class AdvancedButtons(Group):
    margins: tuple = (14, 16)
    text: TextStyle = new(TextStyle)
    change_eye: Button = button('c', 'change eye (<i>c<i>)', 'option', False)
    togg_eye_im: Button = button('e', 'eye images (<i>e<i>)', 'toggle')
    calval: Button = button('m', 'change mode (<i>m<i>)', 'option')
    continue_: Button = button('space', 'continue (<i>space<i>)', 'go')
    calibrate: Button = button('return', r'calibrate\n(<i>enter<i>)', 'go')
    discard: Button = button('d', r'discard\nall (<i>d<i>)', 'back')
    snapshot: Button = button('s', 'snapshot (<i>s<i>)', 'option')
    togg_head: Button = button('h', 'show head (<i>h<i>)', 'toggle')
    togg_gaze: Button = button('g', 'show gaze (<i>g<i>)', 'toggle')
    togg_auto: Button = button('a', 'auto (<i>a<i>)', 'back')
    togg_plot: Button = button('p', 'show plot (<i>p<i>)', 'toggle')


@group
class CalibrationState(Group):
    text: TextStyle = new(TextStyle, size=20)


@group
class PointNumber(Group):
    text: Text = new(Text, font=MONO_FONT, size=12, color=255)


def _advanced_plot():
    plot = Plot()
    plot.but.val_sel.string = 'show pixels (<i>c<i>)'
    return plot


@group
class AdvancedScreen(HeadDisplay, FixationPoint):
    show_head: bool = False         # when the interface opens. There is a button for it
    instruct: Instruction = new(Instruction, size=32, str_fun=_advanced_instruction)
    menu: ValidationMenu = new(ValidationMenu)
    cal_state: CalibrationState = new(CalibrationState)
    avg: Average = new(Average)
    hover: Hover = new(Hover)
    online_gaze: EyeColors = new(EyeColors)
    plot: Plot = dataclasses.field(default_factory=_advanced_plot)
    bg_color: Any = 127
    head_scale: float = .5
    head_pos: Any = None            # None: in the center
    reference_pos: Any = None       # see SetupScreen
    eye_colors: Any = EYE_COLORS
    show_gaze: bool = True          # when the interface opens. There is a button for it
    gaze_history_duration: float = .5
    show_eye_images: bool = True    # when the interface opens. There is a button for it
    eye_image_margin: float = 50
    fix_point: PointNumber = new(PointNumber)
    participant: HeadDisplay = new(HeadDisplay, show_head=False)


@group
class Buttons(Group):
    margins: tuple = (14, 16)
    setup: SetupButtons = new(SetupButtons)
    val: ValidationButtons = new(ValidationButtons)
    advcal: AdvancedButtons = new(AdvancedButtons)


@group
class UI(Group):
    # 1: start with head positioning. 0: start with calibration, or with the results if there are previous calibrations
    start_screen: int = 1
    setup: SetupScreen = new(SetupScreen)
    button: Buttons = new(Buttons)
    plot: Plot = new(Plot)
    cal: CalibrationScreen = new(CalibrationScreen)
    val: ValidationScreen = new(ValidationScreen)
    operator: OperatorScreens = new(OperatorScreens)
    advcal: AdvancedScreen = new(AdvancedScreen)


# ---- calibration ----

@group
class Calibration(FixationPoint):
    point_pos: Any = new(get_cal_val_points, 'calibration')
    # Positions for the eye tracker, if these differ from those on the screen, for example because
    # the participant looks through a mirror. Then also set those in settings.val.
    point_pos_tracker_space: Any = None
    auto_pace: int = 2              # 0: confirm each point. 1: confirm only the first point. 2: do not confirm
    pace_duration: float = .8       # minimum time (s) that each point is shown
    do_random_point_order: bool = True
    bg_color: Any = 127
    # Your own function or object that draws the points, called as draw(win, command, point_id, pos, tick, stage).
    # It returns whether collecting data for the point may start. See "Your own calibration display" in README.md
    draw_function: Any = None
    do_record_eye_images: bool = False
    do_record_ext_signal: bool = False
    point_notify_function: Any = None   # called when a point is completed


@group
class Validation(Group):
    point_pos: Any = new(get_cal_val_points, 'validation')
    point_pos_tracker_space: Any = None
    pace_duration: float = .8
    collect_duration: float = .5    # s
    do_random_point_order: bool = True
    point_notify_function: Any = None


@group
class AdvancedCalibrationPoints(Group):
    point_pos: Any = new(get_cal_val_points, 'calibration')
    pace_duration: float = .8
    point_notify_function: Any = None
    auto_calibrate: bool = False    # calibrate each time when all points that were asked for have been collected


@group
class AdvancedValidationPoints(Group):
    point_pos: Any = new(get_cal_val_points, 'validation')
    pace_duration: float = .8
    collect_duration: float = .5
    point_notify_function: Any = None


@group
class AdvancedCalibration(FixationPoint):
    bg_color: Any = 127
    draw_function: Any = None       # as in Calibration
    do_record_eye_images: bool = False
    do_record_ext_signal: bool = False
    cal: AdvancedCalibrationPoints = new(AdvancedCalibrationPoints)
    val: AdvancedValidationPoints = new(AdvancedValidationPoints)


@group
class Settings(Group):
    """All settings. Get them from ``Titta.get_defaults``, and see ``titta/settings.py`` for what each one does."""
    tracker: str                    # model of the eye tracker
    tracking_mode: str = 'Default'
    sdk_version: int = 1            # major version of the Tobii SDK, 2 for recent eye trackers
    freq: float = None              # sampling frequency in Hz
    include_eye_openness_in_gaze: bool = True   # if the eye tracker can do so at this frequency
    # Needed if there are several eye trackers of this model. If it starts with *, it is only used in that case
    serial_number: str = ''
    license_file: Any = ''          # one or more file names
    num_tries: int = 4              # to find the eye tracker. At most two for version 2 of the SDK
    allow_sdk_fallback: bool = True     # try version 1 if the eye tracker is not found with version 2
    calibration_timeout: float = 30     # seconds to wait for a result
    connect_retry_wait: tuple = (1, 2)  # seconds between attempts, the last one is repeated
    ui: UI = new(UI)
    cal: Calibration = new(Calibration)
    val: Validation = new(Validation)
    advcal: AdvancedCalibration = new(AdvancedCalibration)
    debug_mode: bool = False

    def normalized(self):
        """A copy with colours as (red, green, blue, opacity). Raises an error if a setting is not usable."""
        out = self.copy()
        if out.tracker not in _MODELS:
            raise ValueError(f'Unknown eye tracker model: {out.tracker!r}.')
        if not isinstance(out.num_tries, numbers.Integral) or out.num_tries < 1:
            raise ValueError('settings.num_tries must be a whole number of at least 1.')
        if not isinstance(out.freq, numbers.Real) or not out.freq > 0:
            raise ValueError(f'Set settings.freq, the sampling frequency in Hz. There is no default for {out.tracker}.')
        if out.sdk_version not in (1, 2):
            raise ValueError('settings.sdk_version must be 1 or 2.')
        stages = ('cal', out.cal), ('val', out.val), ('advcal.cal', out.advcal.cal), ('advcal.val', out.advcal.val)
        for name, group in (*stages, ('advcal', out.advcal)):
            for key in ('draw_function', 'point_notify_function'):
                function = getattr(group, key, None)
                if isinstance(function, type):
                    raise ValueError(f'settings.{name}.{key} is a class. Provide an object: {function.__name__}(...).')
                if function is not None and not callable(function):
                    raise ValueError(f'settings.{name}.{key} must be a function, or an object with a __call__ method.')
        for name, points in stages:
            for key in ('point_pos', 'point_pos_tracker_space'):
                pos = getattr(points, key, None)
                if key != 'point_pos' and (pos is None or not len(pos)):
                    if pos is not None:
                        setattr(points, key, None)      # not set
                    continue
                pos = np.empty((0, 2)) if pos is None or not len(pos) else np.array(pos, np.float64)
                if pos.ndim == 1:
                    pos = pos[None]
                if pos.ndim != 2 or pos.shape[1] != 2:
                    raise ValueError(f'settings.{name}.{key} must have an x and a y for each point.')
                setattr(points, key, pos)
        cal, val = out.cal.point_pos_tracker_space, out.val.point_pos_tracker_space
        if (cal is None) != (val is None):
            raise ValueError('Set point_pos_tracker_space either in both settings.cal and settings.val, or in neither.')
        for name, points in (('cal', out.cal), ('val', out.val)):
            pos = points.point_pos_tracker_space
            if pos is None:
                continue
            if pos.shape != points.point_pos.shape:
                raise ValueError(f'settings.{name}.point_pos_tracker_space must have as many points as point_pos.')
            if np.array_equal(pos, points.point_pos):
                raise ValueError(f'settings.{name}.point_pos_tracker_space must not be the same as point_pos.')
        _normalize_ui(out, 'settings')
        return out


# Options that cannot be changed while there is a connection
FIXED = ('tracker', 'serial_number', 'license_file', 'num_tries', 'allow_sdk_fallback', 'sdk_version',
         'connect_retry_wait', 'debug_mode')

# Frequency, version of the SDK and tracking mode
_MODELS = {
    'Tobii Pro Spectrum': (600, 2, 'human'),
    'Tobii Pro Fusion': (120, 2),
    'Tobii Pro Nano': (60, 2),
    'Tobii Pro Spark': (60, 2),
    'Tobii TX300': (300,),
    'Tobii T60 XL': (60,),
    'Tobii Pro X3-120': (120,),
    'Tobii Pro X3-120 EPU': (120,),
    'X2-60_Compact': (60,),
    'X2-30_Compact': (40,),     # it reports 40 Hz, not its actual 30 Hz
    'Tobii X60': (60,),
    'Tobii X120': (120,),
    'Tobii T60': (60,),
    'Tobii T120': (120,),
    'IS4_Large_Peripheral': (90,),
}


def get_defaults(tracker):
    """Default settings for a model of eye tracker, or for one that ``titta.sdk`` found.

    Raises ValueError if the model is unknown.
    """
    if not isinstance(tracker, str):
        settings = get_defaults(tracker.model)
        settings.serial_number = tracker.serial_number
        settings.sdk_version = int(get(tracker, 'sdk_major_version'))
        return settings
    if tracker not in _MODELS:
        raise ValueError(f'Unknown eye tracker model: {tracker!r}.')
    settings = Settings(tracker)
    for name, value in zip(('freq', 'sdk_version', 'tracking_mode'), _MODELS[tracker]):
        setattr(settings, name, value)
    return settings


def to_rgba(color):
    """A colour as (red, green, blue, opacity)."""
    c = tuple(np.atleast_1d(color).tolist()) if isinstance(color, np.ndarray) else tuple(color) if isinstance(color, (list, tuple)) else (color,)
    if len(c) in (1, 2):
        c = c[:1] * 3 + c[1:]
    if len(c) == 3:
        c += (255,)
    if len(c) != 4 or not all(isinstance(x, numbers.Real) and 0 <= x <= 255 for x in c):
        raise ValueError(f'Not a colour: {color!r}. Use one or three numbers of 0 to 255, optionally followed by the opacity.')
    return c


def _eye_colors(colors):
    if not isinstance(colors, (list, tuple, np.ndarray)) or len(colors) != 2:
        raise ValueError(f'Provide a colour for each of the two eyes, not {colors!r}.')
    return tuple(to_rgba(c) for c in colors)


def _button_colors(colors):
    if not isinstance(colors, (list, tuple, np.ndarray)) or not any(isinstance(c, (list, tuple, np.ndarray)) for c in colors):
        if np.size(colors) == 2:
            raise ValueError(f'{colors!r} can mean two greys, or a grey and its opacity. Write ((0,), (255,)) for two greys, '
                             'and ((0, 255),) for one with opacity.')
        return to_rgba(colors)
    if len(colors) > 3:
        raise ValueError('Provide at most three colours for a button.')
    return tuple(to_rgba(c) for c in colors)


def _key_names(keys):
    """One name, or several, in lower case as those of PsychoPy are."""
    several = isinstance(keys, (list, tuple))
    if not (keys or several) or not all(isinstance(k, str) for k in (keys if several else [keys])):
        raise ValueError(f'Provide the name of a key, or a list of names, not {keys!r}.')
    return tuple(k.lower() for k in keys) if several else keys.lower()


def _normalize_ui(settings, path):
    """Make colours and names of keys uniform."""
    for name in settings.__dataclass_fields__:
        value = getattr(settings, name)
        if isinstance(value, Group):
            _normalize_ui(value, f'{path}.{name}')
            continue
        convert = None
        if name == 'accelerator':
            convert = _key_names
        elif name.endswith(('color', 'colors', '_clr', 'color_active', '_clr_pos_missing')):
            convert = _eye_colors if name == 'eye_colors' else _button_colors if isinstance(settings, Button) else to_rgba
        if convert is not None:
            try:
                setattr(settings, name, convert(value))
            except ValueError as e:
                raise ValueError(f'{path}.{name}: {e}') from None
