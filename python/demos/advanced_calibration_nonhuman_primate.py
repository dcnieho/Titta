"""Advanced calibration for participants who cannot follow instructions, designed for nonhuman primates.

A controller first trains the participant to look at the screen and at a video, and then
calibrates and validates with videos. The participant is rewarded for looking.

Press the button "auto", or a, to switch the controller on. When it finished calibrating,
change to validation with m, and switch it on again. Continue with space.

Hold j to give a reward, and press x to skip the training.

Please also cite https://doi.org/10.3758/s13428-024-02540-y when you use this. A video about
it is at https://www.youtube.com/watch?v=THui9tIrM2s.
"""
from pathlib import Path

import numpy as np
import psychopy
from psychopy import visual

from titta import Titta
from titta.calibration import NonHumanPrimateController, VideoDisplay, VideoPlayer
from titta.reward import RewardProvider

SCREEN_PARTICIPANT, SCREEN_OPERATOR = 1, 0
FOLDER = Path(psychopy.__file__).parent
VIDEOS = [FOLDER / 'assets/default.mp4', *FOLDER.glob('demos/coder/stimuli/*.mp4')]
BACKGROUND = 127
CAL_POINTS = [6, 7]         # or [3, 6, 7], or [3, 1, 2, 4, 5]

settings = Titta.get_defaults('Tobii Pro Spectrum')
settings.advcal.bg_color = BACKGROUND
display = settings.advcal.draw_function = VideoDisplay(bg_color=BACKGROUND)
settings.ui.advcal.show_head = True
# Two more points: 6 and 7
settings.advcal.cal.point_pos = np.vstack([settings.advcal.cal.point_pos, [(.65, .35), (.35, .65)]])
settings.advcal.val.point_pos = [(x, y) for y in (1 / 3, 2 / 3) for x in (.2, .4, .6, .8)]

win = visual.Window(fullscr=True, screen=SCREEN_PARTICIPANT, units='pix', color='gray',
                    multiSample=True, numSamples=4, infoMsg='')
operator_win = visual.Window(fullscr=True, screen=SCREEN_OPERATOR, units='pix', color='gray', waitBlanking=False,
                             multiSample=True, numSamples=4, infoMsg='')
display.player = VideoPlayer(win, VIDEOS)       # loads the videos

tracker = Titta(settings)
tracker.init()

reward = RewardProvider(duty_cycle=170)     # only prints. For a juice pump, use titta.reward.JuicePumper
controller = NonHumanPrimateController(tracker, display, win.size, reward, force_reward_button='j', skip_training_button='x')
controller.set_cal_points(CAL_POINTS)
controller.set_val_points(range(1, 9))
# With a first point in the center, compute a calibration for it before continuing with the other points
controller.cal_after_first_collected = CAL_POINTS[0] == 3
controller.log_actions = True
controller.log_function = tracker.send_message

tracker.calibrate_advanced((win, operator_win), controller=controller)
display.player.close()
tracker.collect_session_data().save('primate', append_version=True)
tracker.deinit()
operator_win.close()
win.close()
