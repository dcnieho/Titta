"""Calibrate with animated GIFs."""
from pathlib import Path

from psychopy import visual

from titta import Titta
from titta.calibration import ImageDisplay

FOLDER = Path(__file__).parents[2] / 'demo_experiments/assets'
FILES = [FOLDER / 'colorWheel.gif', FOLDER / 'flower.gif']
DURATIONS = [.05] * 30 + [.15] * 22     # seconds: the first file has 30 images, and the second has 22

settings = Titta.get_defaults('Tobii Pro Spectrum')
# With restart_for_each_point=False, the animation instead goes on at the next point
display = settings.cal.draw_function = ImageDisplay(FILES, DURATIONS)

win = visual.Window(fullscr=True, units='pix', color='gray', multiSample=True, numSamples=4, infoMsg='')
display.load(win)       # optional, so that the first point does not need to wait for it

tracker = Titta(settings)
tracker.init()
tracker.calibrate(win)
tracker.collect_session_data().save('./images', append_version=True)
tracker.deinit()
win.close()
