"""Advanced calibration for participants who cannot follow instructions, designed for nonhuman primates.

A controller first trains the participant to look at the screen and at a video, and then
calibrates and validates with videos. The participant is rewarded for looking.

Press the button "auto", or a, to switch the controller on. When it finished calibrating,
change to validation with m, and switch it on again. Continue with space.

Then some images are shown. Each appears once the participant has looked at the fixation point for a while. Looking at
the fixation point and the images is rewarded too.

Hold j to give a reward, and press x to skip the training.

Please also cite https://doi.org/10.3758/s13428-024-02540-y when you use this. A video about
it is at https://www.youtube.com/watch?v=THui9tIrM2s.
"""
from pathlib import Path

import numpy as np
import psychopy
from psychopy import core, logging, visual

from titta import Titta, get_gaze_duration_in_area, stimulus_info
from titta.calibration import NonHumanPrimateController, VideoDisplay, VideoPlayer
from titta.reward import RewardProvider
from titta.time import to_system_time
from titta.ui import draw_live_gaze
from titta.ui.input import keys_down

SCREEN_PARTICIPANT, SCREEN_OPERATOR = 1, 0
FOLDER = Path(psychopy.__file__).parent
VIDEOS = [FOLDER / 'assets/default.mp4', *FOLDER.glob('demos/coder/stimuli/*.mp4')]
BACKGROUND = 127
CAL_POINTS = [6, 7]         # or [3, 6, 7], or [3, 1, 2, 4, 5]
IMAGES = [Path(__file__).parents[2] / 'demo_experiments/assets' / name for name in ('im1.jpeg', 'im2.jpeg', 'im3.jpeg')]
FIXATION_MARGIN = 100       # pixels: gaze can be this far from the fixation point, horizontally and vertically
FIXATION_TIME = .35         # seconds that the participant has to look at the fixation point
IMAGE_TIME = 4
PAUSE_TIME = 1
REFRESH_RATE = 60           # of the screen of the participant, in Hz. This is checked
REWARD_KEY = 'j'
LIVE_GAZE_TIME = .5         # how much of the most recent gaze the operator sees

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
frame_rate = 1 / win.monitorFramePeriod
if abs(frame_rate - REFRESH_RATE) > .05 * REFRESH_RATE:
    raise RuntimeError(f'Expected a refresh rate of {REFRESH_RATE} Hz, but got {frame_rate:.1f} Hz.')
frame_time = 1 / frame_rate
display.player = VideoPlayer(win, VIDEOS)       # loads the videos

tracker = Titta(settings)
tracker.init()

reward = RewardProvider(duty_cycle=170)     # only prints. For a juice pump, use titta.reward.JuicePumper
controller = NonHumanPrimateController(tracker, display, win.size, reward, force_reward_button=REWARD_KEY, skip_training_button='x')
controller.set_cal_points(CAL_POINTS)
controller.set_val_points(range(1, 9))
# With a first point in the center, compute a calibration for it before continuing with the other points
controller.cal_after_first_collected = CAL_POINTS[0] == 3
controller.log_actions = True
controller.log_function = tracker.send_message

tracker.calibrate_advanced((win, operator_win), controller=controller)
display.player.close()

# Load the images for both screens
scale = min(operator_win.size / win.size)
fixation = visual.Circle(win, win.size[0] / 200, fillColor='black', lineColor=None)
operator_fixation = visual.Circle(operator_win, win.size[0] / 200 * scale, fillColor='black', lineColor=None)
images, operator_images = [], []
for file in IMAGES:
    image = visual.ImageStim(win, file)
    image.size *= min(1, *(win.size / image.size))
    images.append(image)
    operator_images.append(visual.ImageStim(operator_win, file, size=image.size * scale))
stimuli = [stimulus_info(image) for image in images]
outline = visual.Rect(operator_win, fillColor=None, lineColor='red', lineWidth=4)
label = visual.TextStim(operator_win, pos=(20 - operator_win.size[0] / 2, operator_win.size[1] / 2 - 30), color='black', height=24,
                        anchorHoriz='left', alignText='left')


def show(stimulus, operator_stimulus, message, rect=None, duration=None, looking_time=None):
    """Show a stimulus until the participant looked long enough at ``rect`` (left, top, right, bottom), or for a duration.

    Looking there is rewarded. The operator sees the same, with live gaze. None as stimulus is an empty screen.
    """
    if stimulus:
        stimulus.draw()
    t = win.flip()
    tracker.send_message(message, t)
    start, state, is_inside = to_system_time(t), None, False
    if rect is not None:
        left, top, right, bottom = rect
        corners = (left, top), (right, top), (right, bottom), (left, bottom)
        outline.size = (right - left) * scale, (bottom - top) * scale
        outline.pos = ((left + right - win.size[0]) / 2 * scale, (win.size[1] - top - bottom) / 2 * scale)
    try:
        while duration is None or t + duration - logging.defaultClock.getTime() > 3 * frame_time:
            if operator_stimulus:
                operator_stimulus.draw()
            if rect is not None:
                looked, is_inside, state = get_gaze_duration_in_area(tracker, start, None, win.size, corners, True, state)
                if looking_time is not None and is_inside and looked > looking_time:
                    return
                outline.draw()
                is_rewarding = is_inside or REWARD_KEY in keys_down()
                (reward.start if is_rewarding else reward.stop)()
                reward.tick()
                label.text = f'reward: {"on" if is_rewarding else "off"}'
                label.draw()
            draw_live_gaze(operator_win, tracker.buffer.peek_n('gaze', round(LIVE_GAZE_TIME * tracker.frequency)), LIVE_GAZE_TIME,
                           resolution=win.size)
            operator_win.flip()
    finally:
        reward.stop()
    core.wait(max(0, t + duration - .75 * frame_time - logging.defaultClock.getTime()))


tracker.buffer.start('gaze')
tracker.wait_for('gaze')
center = np.tile(win.size / 2, 2)
fixation_rect = center + np.array([-1, -1, 1, 1]) * FIXATION_MARGIN
for image, operator_image, stimulus in zip(images, operator_images, stimuli):
    name, rect = stimulus.fInfo.name, stimulus.scrRect
    show(fixation, operator_fixation, 'FIX ON', fixation_rect, looking_time=FIXATION_TIME)
    show(image, operator_image, 'STIM ON: {} [{:.0f} {:.0f} {:.0f} {:.0f}]'.format(name, *rect), rect, IMAGE_TIME)
    show(None, None, f'STIM OFF: {name}', duration=PAUSE_TIME)
reward.close()

session = tracker.collect_session_data()
session.expt = {'resolution': win.size, 'stim': stimuli}
session.save('./primate', append_version=True)
tracker.deinit()
operator_win.close()
win.close()
