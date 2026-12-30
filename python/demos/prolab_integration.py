"""Record with Tobii Pro Lab and Titta at the same time.

Before running this:

1. Open an External Presenter project in Pro Lab, and fill in its name at PROJECT below.
2. Go to the Record tab, and check that the right eye tracker is selected there.
3. Check that the button of the external presenter is red and says 'not connected'.

If Pro Lab runs on another computer, fill in the address of that computer at HOST. With
DUMMY = True, this script runs without an eye tracker and without Pro Lab.
"""
from pathlib import Path

import numpy as np
from psychopy import visual

from titta import Titta, get_validation_quality_message, stimulus_info
from titta.prolab import TalkToProLab, make_aoi_tag, media_position

PROJECT = 'EPTest'
HOST = 'localhost'
PARTICIPANT = 'tester'
RECORDING = 'recording1'
DUMMY = False
REFRESH_RATE = 60       # of the screen, in Hz. This is checked

FIXATION_TIME = .5      # seconds
IMAGE_TIME = 4
FOLDER = Path(__file__).parents[2] / 'demo_experiments/assets'
FILES = [FOLDER / 'im1.jpeg', FOLDER / 'im2.jpeg', FOLDER / 'im3.jpeg']

tracker = Titta(Titta.get_defaults('Tobii Pro Spectrum'), dummy=DUMMY)
tracker.init()
prolab = TalkToProLab(PROJECT, HOST, dummy=DUMMY)
prolab.create_participant(PARTICIPANT, allow_existing=True)     # adds a recording if this participant exists

win = visual.Window(fullscr=True, units='pix', color='gray', multiSample=True, numSamples=4, infoMsg='')
frame_rate = 1 / win.monitorFramePeriod
if abs(frame_rate - REFRESH_RATE) > .05 * REFRESH_RATE:
    raise RuntimeError(f'Expected a refresh rate of {REFRESH_RATE} Hz, but got {frame_rate:.1f} Hz.')
calibration = tracker.calibrate(win)

# Prepare the stimuli, and upload them. Media that the project already has are not uploaded again
radius = win.size[0] / 100
fixation = visual.Circle(win, radius, fillColor='black', lineColor=None)
images = [visual.ImageStim(win, file) for file in FILES]
for image in images:
    image.size *= min(1, *(win.size / image.size))      # make it smaller if it does not fit on the screen

fixation.draw()
picture = win.getMovieFrame(buffer='back')      # what the screen will look like
win.clearBuffer()
fixation_id = prolab.find_media('fixation point')
if fixation_id is None:
    fixation_id = prolab.upload_media(picture, 'fixation point')
    # An area of interest twice as large as the point
    corners = np.array([(-1, -1), (1, -1), (1, 1), (-1, 1)]) * 2 * radius + np.array(picture.size) / 2
    prolab.attach_aoi_to_image('fixation point', 'fixation point', (255, 0, 0), corners, make_aoi_tag('fixation point', 'points'))
image_ids = [prolab.upload_media(file, file.stem) for file in FILES]


def show(stimulus, duration, message):
    """Show a stimulus, and return when it appeared. It stays on the screen until the next flip."""
    stimulus.draw()
    start = win.flip()
    tracker.send_message(message, start)
    for _ in range(round(duration * frame_rate) - 1):
        stimulus.draw()
        win.flip()
    return start


tracker.buffer.start('gaze')
prolab.start_recording(RECORDING, *win.size)
if calibration and not calibration.was_skipped:      # there is none in dummy mode
    prolab.send_custom_event('validationResult', get_validation_quality_message(calibration))
tracker.wait_for('gaze')

for file, image, image_id in zip(FILES, images, image_ids):
    fixation_start = show(fixation, FIXATION_TIME, 'FIX ON')
    image_start = show(image, IMAGE_TIME, f'STIM ON: {file.name}')
    image_end = win.flip()
    tracker.send_message(f'STIM OFF: {file.name}', image_end)

    # Send the events after the trial, as this waits for Pro Lab. The times are those of the flips
    prolab.send_stimulus_event(fixation_id, fixation_start)     # until the image
    prolab.send_stimulus_event(image_id, image_start, image_end, position=media_position(image), background=127)

    for _ in range(round(frame_rate)):      # a second between trials
        win.flip()

prolab.stop_recording()
prolab.finalize_recording()     # this then has to be confirmed in Pro Lab

tracker.buffer.stop('gaze')
session = tracker.collect_session_data()
session.expt = {'resolution': win.size, 'stim': [stimulus_info(image) for image in images]}
if prolab.is_two_computer_setup:
    session.ttpl = {'sync_history': prolab.get_sync_history()}
session.save('./prolab', append_version=True)

prolab.close()
tracker.deinit()
win.close()
