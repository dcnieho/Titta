"""The shortest complete experiment: calibrate, show pictures, and save the data.

experiment.py shows more of what is possible.
"""
from pathlib import Path

from psychopy import visual

from titta import Titta, stimulus_info

DUMMY = False           # True: use the mouse instead of an eye tracker
REFRESH_RATE = 60       # of the screen, in Hz. This is checked
FIXATION_TIME = .5      # seconds
IMAGE_TIME = 4
PAUSE_TIME = 1          # between trials
FOLDER = Path(__file__).parents[2] / 'demo_experiments/assets'
FILES = [FOLDER / 'im1.jpeg', FOLDER / 'im2.jpeg', FOLDER / 'im3.jpeg']

tracker = Titta('Tobii Pro Spectrum', dummy=DUMMY)
tracker.init()

win = visual.Window(fullscr=True, units='pix', color='gray', multiSample=True, numSamples=4, infoMsg='')
frame_rate = 1 / win.monitorFramePeriod
if abs(frame_rate - REFRESH_RATE) > .05 * REFRESH_RATE:
    raise RuntimeError(f'Expected a refresh rate of {REFRESH_RATE} Hz, but got {frame_rate:.1f} Hz.')
tracker.calibrate(win)

fixation = visual.Circle(win, win.size[0] / 200, fillColor='black', lineColor=None)
images = [visual.ImageStim(win, file) for file in FILES]
for image in images:
    image.size *= min(1, *(win.size / image.size))      # make it smaller if it does not fit on the screen

tracker.buffer.start('gaze')
tracker.wait_for('gaze')        # until gaze arrives

for file, image in zip(FILES, images):
    for frame in range(round(FIXATION_TIME * frame_rate)):
        fixation.draw()
        t = win.flip()
        if frame == 0:
            tracker.send_message('FIX ON', t)
    for frame in range(round(IMAGE_TIME * frame_rate)):
        image.draw()
        t = win.flip()
        if frame == 0:
            tracker.send_message(f'STIM ON: {file.name}', t)
    for frame in range(round(PAUSE_TIME * frame_rate)):
        t = win.flip()
        if frame == 0:
            tracker.send_message(f'STIM OFF: {file.name}', t)

session = tracker.collect_session_data()    # this also stops the recording
session.expt = {'resolution': win.size, 'stim': [stimulus_info(image) for image in images]}     # for the analysis
session.save('./minimal', append_version=True)

tracker.deinit()
win.close()
