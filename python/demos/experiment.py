"""An experiment with pictures, with everything that is commonly needed.

It calibrates both eyes together or one after the other, stores how the calibration went, records gaze and eye images,
and saves the data with a description of the stimuli.

The data are saved in the current folder. To analyze them, copy the .h5 file to demo_analysis/data/recordings and run
the scripts in demo_analysis.
"""
from pathlib import Path

from psychopy import visual

from titta import Titta, stimulus_info
from titta.calibration import AnimatedDisplay

DUMMY = False                       # True: use the mouse instead of an eye tracker. There is then no calibration
REFRESH_RATE = 60                   # of the screen, in Hz. This is checked
CALIBRATE_EACH_EYE = False          # True: calibrate the left eye, and then the right eye
FIXATION_TIME = .5                  # seconds
IMAGE_TIME = 4
PAUSE_TIME = 1                      # between trials
FOLDER = Path(__file__).parents[2] / 'demo_experiments/assets'
FILES = [FOLDER / 'im1.jpeg', FOLDER / 'im2.jpeg', FOLDER / 'im3.jpeg']


def store_point(event):
    """Titta calls this when data of a calibration or validation point were collected."""
    x, y = event.pos_norm
    status = 'collected'
    if event.type == 'cal_collect_done' and event.result.status != 0:
        status = f'failed ({event.result.status_string})'
    event.tracker.send_message(f'{event.stage} point {event.point_id} at ({x:.2f},{y:.2f}): {status}')


settings = Titta.get_defaults('Tobii Pro Spectrum')
settings.debug_mode = True          # show messages and what the eye tracker does, not needed in an experiment
settings.cal.draw_function = AnimatedDisplay()
settings.cal.point_notify_function = settings.val.point_notify_function = store_point

tracker = Titta(settings, dummy=DUMMY)
tracker.init()

win = visual.Window(fullscr=True, units='pix', color='gray', multiSample=True, numSamples=4, infoMsg='')
frame_rate = 1 / win.monitorFramePeriod
if abs(frame_rate - REFRESH_RATE) > .05 * REFRESH_RATE:
    raise RuntimeError(f'Expected a refresh rate of {REFRESH_RATE} Hz, but got {frame_rate:.1f} Hz.')

if CALIBRATE_EACH_EYE:
    settings = tracker.get_options()
    buttons = settings.ui.button
    continue_text = buttons.val.continue_.string
    buttons.setup.cal.string = 'calibrate left eye (<i>spacebar<i>)'
    buttons.val.continue_.string = 'calibrate other eye (<i>spacebar<i>)'
    tracker.set_options(settings)
    calibration = tracker.calibrate(win, 'left', flag=1)
    if calibration and not calibration.was_skipped:
        buttons.setup.cal.string = 'calibrate right eye (<i>spacebar<i>)'
        buttons.val.continue_.string = continue_text
        tracker.set_options(settings)
        tracker.calibrate(win, 'right', flag=2)
else:
    tracker.calibrate(win)

# Load all stimuli before the trials, as this takes time
fixation = visual.Circle(win, win.size[0] / 200, fillColor='black', lineColor=None)
images = [visual.ImageStim(win, file) for file in FILES]
for image in images:
    image.size *= min(1, *(win.size / image.size))      # make it smaller if it does not fit on the screen
stimuli = [stimulus_info(image) for image in images]    # where they are on the screen, for the analysis


def show(stimulus, duration, message):
    """Show a stimulus. It stays on the screen until the next flip."""
    for frame in range(round(duration * frame_rate)):
        stimulus.draw()
        t = win.flip()
        if frame == 0:
            tracker.send_message(message, t)    # with the time at which the stimulus appeared


tracker.buffer.start('gaze')
tracker.wait_for('gaze')        # until gaze arrives

for trial, (image, stimulus) in enumerate(zip(images, stimuli)):
    # From the second picture on, also record eye images if this eye tracker can do that
    if trial == 1 and tracker.buffer.has_stream('eye_image'):
        tracker.buffer.start('eye_image')
    name = stimulus.fInfo.name
    left, top, right, bottom = stimulus.scrRect
    show(fixation, FIXATION_TIME, 'FIX ON')
    show(image, IMAGE_TIME, f'STIM ON: {name} [{left:.0f} {top:.0f} {right:.0f} {bottom:.0f}]')
    t = win.flip()
    tracker.send_message(f'STIM OFF: {name}', t)
    for _ in range(round(PAUSE_TIME * frame_rate) - 1):
        win.flip()

tracker.stop_record_all()

# Take the data out of the buffers, and add what you want to know about the experiment
session = tracker.collect_session_data()
session.expt = {'resolution': win.size, 'stim': stimuli}
session.save('./experiment', append_version=True)
# To save gaze and messages as text files:
# session.save_tsv('./experiment', append_version=True)

tracker.deinit()
win.close()
