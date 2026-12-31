"""An experiment with a second screen for the operator, who sees the stimuli with live gaze of the participant.

The screen of the operator is only updated while there is enough time until the next change on the screen of the
participant, so that it does not affect the timing of the stimuli. The screens can have different resolutions.
"""
from pathlib import Path

from psychopy import core, logging, visual

from titta import Titta, stimulus_info
from titta.calibration import AnimatedDisplay
from titta.ui import draw_live_gaze

DUMMY = False                       # True: use the mouse instead of an eye tracker. There is then no calibration
SCREEN_PARTICIPANT, SCREEN_OPERATOR = 1, 0
REFRESH_RATE = 60                   # of the screen, in Hz. This is checked
FIXATION_TIME = .5                  # seconds
IMAGE_TIME = 4
PAUSE_TIME = 1                      # between trials
LIVE_GAZE_TIME = .5                 # how much of the most recent gaze is shown
FOLDER = Path(__file__).parents[2] / 'demo_experiments/assets'
FILES = [FOLDER / 'im1.jpeg', FOLDER / 'im2.jpeg', FOLDER / 'im3.jpeg']

settings = Titta.get_defaults('Tobii Pro Spectrum')
settings.cal.draw_function = AnimatedDisplay()
settings.ui.operator.gaze_history_duration = LIVE_GAZE_TIME
# With a separate screen for the operator, the participant needs less detail
settings.ui.setup.instruct.str_fun = lambda x, y, z, ref_x, ref_y, ref_z: 'Position yourself such that the two circles overlap.'

tracker = Titta(settings, dummy=DUMMY)
tracker.init()

win = visual.Window(fullscr=True, screen=SCREEN_PARTICIPANT, units='pix', color='gray',
                    multiSample=True, numSamples=4, infoMsg='')
# Do not wait for this screen when showing something on it
operator_win = visual.Window(fullscr=True, screen=SCREEN_OPERATOR, units='pix', color='gray', waitBlanking=False,
                             multiSample=True, numSamples=4, infoMsg='')
frame_rate = 1 / win.monitorFramePeriod
if abs(frame_rate - REFRESH_RATE) > .05 * REFRESH_RATE:
    raise RuntimeError(f'Expected a refresh rate of {REFRESH_RATE} Hz, but got {frame_rate:.1f} Hz.')
frame_time = 1 / frame_rate

tracker.calibrate((win, operator_win))

# Load all stimuli for both screens before the trials, as this takes time
scale = min(operator_win.size / win.size)
fixation = visual.Circle(win, win.size[0] / 200, fillColor='black', lineColor=None)
operator_fixation = visual.Circle(operator_win, win.size[0] / 200 * scale, fillColor='black', lineColor=None)
images, operator_images = [], []
for file in FILES:
    image = visual.ImageStim(win, file)
    image.size *= min(1, *(win.size / image.size))      # make it smaller if it does not fit on the screen
    images.append(image)
    operator_images.append(visual.ImageStim(operator_win, file, size=image.size * scale))
stimuli = [stimulus_info(image) for image in images]    # where they are on the screen, for the analysis


def show(stimulus, operator_stimulus, duration, message):
    """Show a stimulus to the participant, and the same with live gaze to the operator. None: an empty screen.

    Returns just before the end of the duration. The next flip then is on time. The stimulus stays until that flip.
    """
    if stimulus:
        stimulus.draw()
    t = win.flip()
    tracker.send_message(message, t)
    end = t + duration
    while end - logging.defaultClock.getTime() > 3 * frame_time:
        if operator_stimulus:
            operator_stimulus.draw()
        gaze = tracker.buffer.peek_n('gaze', round(LIVE_GAZE_TIME * tracker.frequency))
        draw_live_gaze(operator_win, gaze, LIVE_GAZE_TIME, resolution=win.size)
        operator_win.flip()
    core.wait(max(0, end - .75 * frame_time - logging.defaultClock.getTime()))


tracker.buffer.start('gaze')
tracker.wait_for('gaze')        # until gaze arrives

for image, operator_image, stimulus in zip(images, operator_images, stimuli):
    name = stimulus.fInfo.name
    left, top, right, bottom = stimulus.scrRect
    show(fixation, operator_fixation, FIXATION_TIME, 'FIX ON')
    show(image, operator_image, IMAGE_TIME, f'STIM ON: {name} [{left:.0f} {top:.0f} {right:.0f} {bottom:.0f}]')
    show(None, None, PAUSE_TIME, f'STIM OFF: {name}')

session = tracker.collect_session_data()    # this also stops the recording
session.expt = {'resolution': win.size, 'stim': stimuli}
session.save('./two_screens', append_version=True)

tracker.deinit()
operator_win.close()
win.close()
