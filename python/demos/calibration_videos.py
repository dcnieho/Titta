"""Calibrate with videos."""
from pathlib import Path

import psychopy
from psychopy import visual

from titta import Titta
from titta.calibration import VideoDisplay, VideoPlayer

FOLDER = Path(psychopy.__file__).parent
FILES = [FOLDER / 'assets/default.mp4', *FOLDER.glob('demos/coder/stimuli/*.mp4')]
SIZE = 150, 150
BACKGROUND = 127

settings = Titta.get_defaults('Tobii Pro Spectrum')
settings.cal.bg_color = BACKGROUND
display = settings.cal.draw_function = VideoDisplay(size=SIZE, bg_color=BACKGROUND)     # a round video, do_mask=False for a square one

win = visual.Window(fullscr=True, units='pix', color='gray', multiSample=True, numSamples=4, infoMsg='')
display.player = VideoPlayer(win, FILES, volume=1)      # loads the videos

tracker = Titta(settings)
tracker.init()
tracker.calibrate(win)
display.player.close()
tracker.collect_session_data().save('./videos', append_version=True)
tracker.deinit()
win.close()
