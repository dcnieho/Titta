"""Advanced calibration, for participants who cannot follow instructions, such as infants and animals.

The operator decides which point is shown when, and sees the result immediately. This needs a second screen. Click a
point or press its number to show it, press enter to calibrate, m to change to validation and space to continue. All
keys are listed in help(Titta.calibrate_advanced).

advanced_calibration_auto.py and advanced_calibration_nonhuman_primate.py show how to let a controller do this. For an
experiment that shows live gaze to the operator after the calibration, see experiment_two_screens.py.

Please also cite https://doi.org/10.3758/s13428-024-02540-y when you use the advanced calibration.
"""
from psychopy import visual

from titta import Titta
from titta.calibration import AnimatedDisplay

DUMMY = False           # True: run without an eye tracker. There is then no calibration
SCREEN_PARTICIPANT, SCREEN_OPERATOR = 1, 0


def store_event(event):
    """Titta calls this for everything that happens during the calibration, see help(titta.PointEvent)."""
    text = event.type
    if event.point_id is not None:
        x, y = event.pos_norm
        text += f', point {event.point_id} at ({x:.2f},{y:.2f})'
    event.tracker.send_message(text)


settings = Titta.get_defaults('Tobii Pro Spectrum')
settings.debug_mode = True          # show messages and what the eye tracker does, not needed in an experiment
settings.advcal.draw_function = AnimatedDisplay()
settings.advcal.cal.point_notify_function = settings.advcal.val.point_notify_function = store_event
# The screen of the operator
settings.ui.advcal.gaze_history_duration = .5       # seconds of gaze that are shown
settings.ui.advcal.fix_point.text.size = 24         # numbers of the points

tracker = Titta(settings, dummy=DUMMY)
tracker.init()

win = visual.Window(fullscr=True, screen=SCREEN_PARTICIPANT, units='pix', color='gray',
                    multiSample=True, numSamples=4, infoMsg='')
operator_win = visual.Window(fullscr=True, screen=SCREEN_OPERATOR, units='pix', color='gray', waitBlanking=False,
                             multiSample=True, numSamples=4, infoMsg='')

calibration = tracker.calibrate_advanced((win, operator_win))
# To check the calibration later in the experiment, and calibrate again if needed:
# calibration = tracker.calibrate_advanced((win, operator_win), previous=calibration)

# The experiment comes here

tracker.collect_session_data().save('./advanced_calibration', append_version=True)
tracker.deinit()
operator_win.close()
win.close()
