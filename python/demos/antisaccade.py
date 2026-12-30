"""Pro- and antisaccade task of Antoniades et al. (2013). An internationally standardised antisaccade protocol. Vision Research 84, 1-5.

By default, this runs a short version. The full protocol takes more than 15 minutes, set SHORT = False for that. Fill in
the size and distance of the screen below, as the stimuli have sizes in degrees.

To record with Tobii Pro Lab at the same time, make an External Presenter project there, go to its Record tab, and fill
in the name of the project at PROLAB_PROJECT. The first time, this uploads pictures of the stimuli, with areas of
interest for correct and wrong eye movements.
"""
import numpy as np
from psychopy import core, event, visual

from titta import Titta, gaze_pixels
from titta.calibration import AnimatedDisplay
from titta.prolab import TalkToProLab, make_aoi_tag
from titta.time import to_system_time

DUMMY = False                   # True: use the mouse instead of an eye tracker. There is then no calibration
SHORT = True

# Screen
SCREEN_HEIGHT = 29.7            # cm
VIEWING_DISTANCE = 65           # cm
REFRESH_RATE = 60               # of the screen, in Hz. This is checked

# Tobii Pro Lab
PROLAB_PROJECT = None           # name of the project, or None to not use Pro Lab
PROLAB_DUMMY = False            # True: do as if there is a Pro Lab
PARTICIPANT = 'tester'
RECORDING = 'recording1'
MAX_FIXATION_DISTANCE = 2       # degrees. These three are not part of the standard protocol, adjust them to your needs
MIN_AMPLITUDE = 2               # of an eye movement, in degrees
MAX_DIRECTION = 70              # of an eye movement from horizontal, in degrees

# Blocks: 'P' for prosaccades and 'A' for antisaccades, and the number of trials
BLOCKS = [('P', 10), ('A', 10)] if SHORT else [('P', 60), ('A', 40), ('A', 40), ('A', 40), ('P', 60)]
PRACTICE_TRIALS = {'P': 4, 'A': 4} if SHORT else {'P': 10, 'A': 4}
BREAK_TIME = 5 if SHORT else 60     # between blocks, in seconds

# Times in seconds. That until the target has an exponential distribution, so that it cannot be predicted
MEAN_DELAY, MIN_DELAY, MAX_DELAY = 1.5, 1, 3.5
TARGET_TIME = 1
PAUSE_TIME = 1                  # between trials

# Stimuli, in degrees
FIXATION_SIZE, FIXATION_CENTER_SIZE = .25, .1
TARGET_SIZE = .5
ECCENTRICITY = 8

# After a practice trial, show gaze and whether the first sustained gaze to a side was correct
FEEDBACK_THRESHOLD = .5         # how far gaze has to be to a side, as a fraction of the eccentricity
FEEDBACK_HOLD_TIME = .05        # and for how long, in seconds

SPACE = '\n\n\nPress the spacebar to continue...'
PRACTICE = '\n\nYou will now first do a brief practice.'
INSTRUCTIONS = {
    ('P', True): 'In this task, a central black dot will be shown. Look at the central dot; and as soon as a new dot appears on the '
                 'left or right, look at it as fast as you can.' + PRACTICE + SPACE,
    ('P', False): 'Now, look at the central dot; and as soon as a new dot appears on the left or right, look at it as fast as you '
                  'can.' + SPACE,
    ('A', True): 'Your task will now be different. As before, look at the central dot; but as soon as a new dot appears, look away '
                 'from it in the opposite direction of where the dot appeared, as fast as you can. So if the new dot appears on the '
                 'left, look to the right. You will probably sometimes make mistakes, and this is perfectly normal.' + PRACTICE + SPACE,
    ('A', False): 'Now, look at the central dot; but as soon as a new dot appears, look away from it in the opposite direction of '
                  'where the dot appeared, as fast as you can. So if the new dot appears on the left, look to the right. You will '
                  'probably sometimes make mistakes, and this is perfectly normal.' + SPACE}

settings = Titta.get_defaults('Tobii Pro Spectrum')
settings.cal.draw_function = AnimatedDisplay()
tracker = Titta(settings, dummy=DUMMY)
tracker.init()
prolab = None
if PROLAB_PROJECT:
    prolab = TalkToProLab(PROLAB_PROJECT, dummy=PROLAB_DUMMY)
    prolab.create_participant(PARTICIPANT, allow_existing=True)

win = visual.Window(fullscr=True, units='pix', color='gray', multiSample=True, numSamples=4, infoMsg='')
frame_rate = 1 / win.monitorFramePeriod
if abs(frame_rate - REFRESH_RATE) > .05 * REFRESH_RATE:
    raise RuntimeError(f'Expected a refresh rate of {REFRESH_RATE} Hz, but got {frame_rate:.1f} Hz.')
tracker.calibrate(win)


def to_pixels(degrees):
    """Size on the screen, for something in its center."""
    return np.tan(np.radians(degrees)) * VIEWING_DISTANCE / SCREEN_HEIGHT * win.size[1]


def circle(diameter, color, x=0):
    return visual.Circle(win, to_pixels(diameter) / 2, pos=(x, 0), fillColor=color, lineColor=None)


# Make the stimuli. Each is a list of what to draw
eccentricity = to_pixels(ECCENTRICITY)
text_height = win.size[1] / 45
stimuli = {
    'fixationPoint': [circle(FIXATION_SIZE, 'black'), circle(FIXATION_CENTER_SIZE, 'white')],
    'leftTarget': [circle(TARGET_SIZE, 'black', -eccentricity)],
    'rightTarget': [circle(TARGET_SIZE, 'black', eccentricity)],
    'break': [visual.TextStim(win, 'break', color=(200, 0, 0), colorSpace='rgb255', height=text_height)],
    'blank': []}
instruction_names = {(kind, practice): f"{'Pro' if kind == 'P' else 'Anti'}Sac{'Train' if practice else ''}Instruction"
                     for kind, practice in INSTRUCTIONS}
for key, text in INSTRUCTIONS.items():
    stimuli[instruction_names[key]] = [visual.TextStim(win, text, color='black', height=text_height, wrapWidth=35 * text_height,
                                                       alignText='left')]


def draw(name):
    for stimulus in stimuli[name]:
        stimulus.draw()


def upload(name, media_name, aois=()):
    """Upload a picture of the screen to Pro Lab, if the project does not have it yet. Returns its ID."""
    media_id = prolab.find_media(media_name)
    if media_id is None:
        draw(name)
        media_id = prolab.upload_media(win.getMovieFrame(buffer='back'), media_name)
        win.movieFrames.clear()
        win.clearBuffer()
        for aoi_name, color, vertices, *tags in aois:
            prolab.attach_aoi_to_image(media_name, aoi_name, color, vertices, *tags)
    return media_id


def make_aois(side, kind):
    """Areas for eye movements in the correct and in the wrong direction. ``side`` is -1 for a target on the left."""
    width, height = win.size
    angles = np.radians(np.linspace(-MAX_DIRECTION, MAX_DIRECTION, 20))
    right = to_pixels(MIN_AMPLITUDE) * np.column_stack([np.cos(angles), np.sin(angles)])
    # From there in the same direction to the edges of the screen
    slope = np.tan(np.radians(MAX_DIRECTION))
    if height / 2 / slope > width / 2:
        corners = [(width / 2, width / 2 * slope), (width / 2, -width / 2 * slope)]
    else:
        x = height / 2 / slope
        corners = [(x, height / 2), (width / 2, height / 2), (width / 2, -height / 2), (x, -height / 2)]
    right = np.vstack([right, corners])
    areas = {direction: right * (direction, 1) + win.size / 2 for direction in (-1, 1)}
    correct = side if kind == 'P' else -side
    group = 'prosaccade' if kind == 'P' else 'antisaccade'
    return [('correct', (0, 255, 0), areas[correct], make_aoi_tag('correct', group)),
            ('wrong', (255, 0, 0), areas[-correct], make_aoi_tag('wrong', group))]


media = {}      # IDs of the pictures in Pro Lab
if prolab:
    angles = np.linspace(0, 2 * np.pi, 20, endpoint=False)
    area = to_pixels(MAX_FIXATION_DISTANCE) * np.column_stack([np.cos(angles), np.sin(angles)]) + win.size / 2
    media['fixationPoint'] = upload('fixationPoint', 'fixationPoint', [('fixationPoint', (255, 0, 0), area)])
    for name in ('blank', 'break', *instruction_names.values()):
        media[name] = upload(name, name)
    for side, name in ((-1, 'leftTarget'), (1, 'rightTarget')):
        for kind, suffix in (('P', 'ProSac'), ('A', 'AntiSac')):
            media[name, kind] = upload(name, f'{name}_{suffix}', make_aois(side, kind))


def show(name, duration, message):
    """Show a stimulus. Returns when it appeared. It stays on the screen until the next flip."""
    for frame in range(max(round(duration * frame_rate), 1)):
        draw(name)
        t = win.flip()
        if frame == 0:
            start = t
            tracker.send_message(message, start)
    return start


def pause():
    """Wait for the time between trials, with an empty screen."""
    for _ in range(round(PAUSE_TIME * frame_rate) - 1):
        win.flip()


def tell_prolab(*events):
    """Tell Pro Lab what was shown: (ID of the media, time). Each lasts until the next one.

    Only do this between trials, as it waits for a response of Pro Lab.
    """
    if prolab:
        for media_id, start in events:
            prolab.send_stimulus_event(media_id, start)


def wait_for_space():
    if event.waitKeys(keyList=['space', 'escape']) == ['escape']:
        tracker.deinit()
        if prolab:
            prolab.stop_recording()
            prolab.close()
        core.quit()


def instruct(kind, practice):
    name = instruction_names[kind, practice]
    start = show(name, 0, 'Instruction ON')
    wait_for_space()
    end = win.flip()
    tracker.send_message('Instruction OFF', end)
    tell_prolab((media.get(name), start), (media.get('blank'), end))


def take_break():
    text = stimuli['break'][0]
    for seconds in range(round(BREAK_TIME), -1, -1):
        text.text = f"break\n\n{seconds} second{'s' * (seconds > 1)}" if seconds else 'Press the spacebar to continue...'
        t = show('break', 1 if seconds else 0, f'BREAK ON {seconds}')
        if seconds == round(BREAK_TIME):
            start = t
    wait_for_space()
    end = win.flip()
    tracker.send_message('BREAK OFF', end)
    tell_prolab((media.get('break'), start), (media.get('blank'), end))


def judge(x, times, direction):
    """Whether gaze first went to the correct side (-1 is left). Only for feedback, this does not detect saccades."""
    max_interval = 1.5 / tracker.frequency
    side = first = 0
    for k in range(len(x)):
        new_side = np.sign(x[k]) if abs(x[k]) >= FEEDBACK_THRESHOLD * eccentricity else 0       # 0 if there is no gaze
        if new_side != side or (k and times[k] - times[k - 1] > max_interval):
            side, first = new_side, k
        if side and times[k] - times[first] + 1 / tracker.frequency >= FEEDBACK_HOLD_TIME:
            return 'Correct' if side == direction else 'Incorrect'
    return 'Insufficient data'


def give_feedback(trial):
    """Show gaze during a practice trial, and whether it went to the correct side."""
    # This only looks at the data. They stay in the buffer, to be saved at the end
    gaze = tracker.buffer.peek_time_range('gaze', to_system_time(trial['target_on']), to_system_time(trial['target_off']))
    position, _, _ = gaze_pixels(gaze, win.size, tracker)
    position = (position - win.size / 2) * (1, -1)      # as PsychoPy has it
    times = gaze.system_time_stamp / 1e6
    direction = trial['side'] if trial['kind'] == 'P' else -trial['side']
    result = judge(position[:, 0], times, direction)

    circle(FIXATION_CENTER_SIZE, 'white').draw()
    draw(trial['target'])
    # Draw gaze, without connecting parts with missing samples in between
    connected = np.isfinite(position).all(axis=1)
    connected = connected[:-1] & connected[1:] & (np.diff(times) < 1.5 / tracker.frequency)
    for part in np.split(np.arange(len(position)), np.flatnonzero(~connected) + 1):
        if len(part) > 1:
            visual.ShapeStim(win, vertices=position[part], closeShape=False, fillColor=None, lineColor=(0, 60, 255),
                             colorSpace='rgb255').draw()
    color = {'Correct': (0, 100, 0), 'Incorrect': (180, 0, 0)}.get(result, (0, 0, 0))
    for text, y, text_color in ((result, .32, color), ('Press space to continue', -.32, (0, 0, 0))):
        visual.TextStim(win, text, pos=(0, y * win.size[1]), color=text_color, colorSpace='rgb255', height=text_height).draw()
    start = win.flip()
    tracker.send_message(f'PRACTICE FEEDBACK ON: {result}', start)
    wait_for_space()
    end = win.flip()
    tracker.send_message('PRACTICE FEEDBACK OFF', end)
    if prolab:
        prolab.send_custom_event('PracticeFeedback', result, start)
        prolab.send_custom_event('PracticeFeedbackEnd', time=end)
    return result


# Make the trials. The first block of each kind is preceded by practice
blocks = []
for kind, count in BLOCKS:
    if kind not in {b[0] for b in blocks}:
        blocks.append((kind, True, PRACTICE_TRIALS[kind]))
    blocks.append((kind, False, count))
random = np.random.default_rng()
delays = np.arange(round(MIN_DELAY * frame_rate), round(MAX_DELAY * frame_rate) + 1) / frame_rate      # whole frames
probabilities = np.exp(-delays / MEAN_DELAY)
probabilities /= probabilities.sum()

tracker.buffer.start('gaze')
tracker.wait_for('gaze')        # until gaze arrives
if prolab:
    prolab.start_recording(RECORDING, *win.size)

trials = []
for number, (kind, practice, count) in enumerate(blocks, 1):
    label = f"{number}: {'T' if practice else ''}{kind}"
    tracker.send_message(f'BLOCK START {label}')
    instruct(kind, practice)
    pause()
    for k in range(count):
        side = int(random.choice([-1, 1]))      # not balanced, so that it cannot be predicted
        target = 'leftTarget' if side == -1 else 'rightTarget'
        trial = {'block': number, 'kind': kind, 'practice': practice, 'side': side, 'target': target,
                 'delay': float(random.choice(delays, p=probabilities))}
        trials.append(trial)
        n = len(trials)
        x, y = win.size / 2
        target_position = f'({x + side * eccentricity:.0f} {y:.0f})'
        trial['fixation_on'] = show('fixationPoint', trial['delay'], f'FIX ON {n} ({x:.0f} {y:.0f})')
        trial['target_on'] = show(target, TARGET_TIME, f'TARGET ON {n} {target_position}')
        trial['target_off'] = win.flip()
        tracker.send_message(f'TARGET OFF {n} {target_position}', trial['target_off'])
        tell_prolab((media.get('fixationPoint'), trial['fixation_on']), (media.get((target, kind)), trial['target_on']),
                    (media.get('blank'), trial['target_off']))
        if practice:
            trial['feedback'] = give_feedback(trial)
        pause()
    tracker.send_message(f'BLOCK END {label}')
    if not practice and number < len(blocks):
        take_break()

if prolab:
    # The last stimulus needs an end
    prolab.send_stimulus_event(media['blank'], win.flip(), win.flip())
    prolab.stop_recording()
    prolab.finalize_recording()     # this then has to be confirmed in Pro Lab
    prolab.close()

session = tracker.collect_session_data()    # this also stops the recording
session.expt = {'resolution': win.size, 'trials': trials, 'screen_height': SCREEN_HEIGHT, 'viewing_distance': VIEWING_DISTANCE}
session.save('./antisaccade', append_version=True)

tracker.deinit()
win.close()
