"""Advanced calibration with a controller that shows several points at once, and calibrates the one that is looked at.

Press the button "auto", or a, to switch the controller on. When it is done, look at the
circle for a (printed) reward. Then change to validation with m, or continue with space.

Please also cite https://doi.org/10.3758/s13428-024-02540-y when you use the advanced calibration.
"""
import numpy as np
from psychopy import visual

from titta import Titta
from titta.calibration import MultiStepController, MultiTargetDisplay
from titta.reward import RewardProvider

SCREEN_PARTICIPANT, SCREEN_OPERATOR = 1, 0

settings = Titta.get_defaults('Tobii Pro Spectrum')
display = settings.advcal.draw_function = MultiTargetDisplay()
# Two more points: 6 and 7
settings.advcal.cal.point_pos = np.vstack([settings.advcal.cal.point_pos, [(.5, .1), (.5, .9)]])

win = visual.Window(fullscr=True, screen=SCREEN_PARTICIPANT, units='pix', color='gray',
                    multiSample=True, numSamples=4, infoMsg='')
operator_win = visual.Window(fullscr=True, screen=SCREEN_OPERATOR, units='pix', color='gray', waitBlanking=False,
                             multiSample=True, numSamples=4, infoMsg='')

tracker = Titta(settings)
tracker.init()

reward = RewardProvider(duty_cycle=170)     # only prints. For a juice pump, use titta.reward.JuicePumper
controller = MultiStepController(tracker, display, win.size, reward, cal_after_each_step=True)
controller.set_cal_points([[3], [2, 5, 6], [1, 4, 7]])      # which points in each of three steps
controller.log_actions = True
controller.log_function = tracker.send_message

tracker.calibrate_advanced((win, operator_win), controller=controller)
tracker.collect_session_data().save('./auto', append_version=True)
tracker.deinit()
operator_win.close()
win.close()
