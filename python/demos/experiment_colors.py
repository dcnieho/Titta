"""Change the colors of the calibration interface, here to those that fit a black or a white background.

Every color, text and font can be changed in the settings, see titta/settings.py. Colors in the settings are always
from 0 to 255, whatever the colors of the PsychoPy window are: one number for gray, or (red, green, blue), optionally
followed by the opacity.
"""
from pathlib import Path

from psychopy import visual

from titta import Titta, stimulus_info
from titta.calibration import AnimatedDisplay

DUMMY = False                       # True: use the mouse instead of an eye tracker. There is then no calibration
BACKGROUND = 'black'                # or 'white'
SCREEN_PARTICIPANT = 0
SCREEN_OPERATOR = None              # the number of the screen, to also use one for the operator
REFRESH_RATE = 60                   # of the screen, in Hz. This is checked
FIXATION_TIME = .5                  # seconds
IMAGE_TIME = 4
FILE = Path(__file__).parents[2] / 'demo_experiments/assets/im1.jpeg'

if BACKGROUND == 'black':
    background = 0
    fixation_back, fixation_front = 255, 100
    reference_circle = (255, 0, 0)
    head_edge, head_fill = (255, 255, 0), (255, 255, 0, .3 * 255)
    eye_lid, eye = (210, 210, 0), 255
else:
    background = 255
    fixation_back, fixation_front = 0, 180
    reference_circle = (137, 171, 227)
    head_edge, head_fill = (221, 88, 0), (221, 88, 0, .5 * 255)
    eye_lid, eye = (227, 121, 0), 245

settings = Titta.get_defaults('Tobii Pro Spectrum')

# Position of the head
screens = [settings.ui.setup, settings.ui.operator.setup]
for screen in screens:
    screen.bg_color = background
    screen.instruct.color = fixation_back
    screen.ref_circle_clr = reference_circle
    screen.head_circle_edge_clr = head_edge
    screen.head_circle_fill_clr = head_fill
    screen.eye_lid_clr = eye_lid
    screen.eye_clr = eye

# Calibration. bg_color is always used, also with a display that draws the points
settings.cal.bg_color = background
settings.cal.draw_function = AnimatedDisplay(back_color=(fixation_back,) * 3, front_color=(fixation_front,) * 3)

# Results
settings.ui.val.bg_color = background
settings.ui.val.avg.text.color = fixation_back
settings.ui.val.wait_msg.color = fixation_back

# Fixation points: beside the head, on the screen of the operator, and in the results
operator = settings.ui.operator
operator.cal.bg_color = operator.val.bg_color = background
for points in (settings.ui.setup, settings.ui.val, settings.ui.val.online_gaze, operator.cal, operator.val, operator.val.online_gaze):
    points.fix_back_color = fixation_back
    points.fix_front_color = fixation_front

tracker = Titta(settings, dummy=DUMMY)
tracker.init()

win = visual.Window(fullscr=True, screen=SCREEN_PARTICIPANT, units='pix', color=BACKGROUND,
                    multiSample=True, numSamples=4, infoMsg='')
windows = [win]
if SCREEN_OPERATOR is not None:
    windows.append(visual.Window(fullscr=True, screen=SCREEN_OPERATOR, units='pix', color=BACKGROUND, waitBlanking=False,
                                 multiSample=True, numSamples=4, infoMsg=''))
frame_rate = 1 / win.monitorFramePeriod
if abs(frame_rate - REFRESH_RATE) > .05 * REFRESH_RATE:
    raise RuntimeError(f'Expected a refresh rate of {REFRESH_RATE} Hz, but got {frame_rate:.1f} Hz.')
tracker.calibrate(windows)

fixation = visual.Circle(win, win.size[0] / 200, fillColor=[fixation_back] * 3, lineColor=None, colorSpace='rgb255')
image = visual.ImageStim(win, FILE)
image.size *= min(1, *(win.size / image.size))      # make it smaller if it does not fit on the screen

tracker.buffer.start('gaze')
tracker.wait_for('gaze')        # until gaze arrives
for stimulus, duration, message in ((fixation, FIXATION_TIME, 'FIX ON'), (image, IMAGE_TIME, f'STIM ON: {FILE.name}')):
    for frame in range(round(duration * frame_rate)):
        stimulus.draw()
        t = win.flip()
        if frame == 0:
            tracker.send_message(message, t)
tracker.send_message(f'STIM OFF: {FILE.name}', win.flip())

session = tracker.collect_session_data()    # this also stops the recording
session.expt = {'resolution': win.size, 'stim': [stimulus_info(image)]}
session.save('./colors', append_version=True)

tracker.deinit()
for window in windows:
    window.close()
