"""Networked experiment: find Wally, while seeing where the other participants look. Start master.py first.

Run this on the computer of each participant, which needs an eye tracker. See README.md in this folder.

Please also cite https://doi.org/10.3758/s13428-025-02714-2 when you use Titta with LSL.
"""
import json
import math
import socket
import time
from pathlib import Path

import numpy as np
import pylsl
from communication import check_wait, is_pressed, make_outlet, receive, wait_for, warm_up
from gaze_filter import OlssonFilter
from psychopy import visual

from titta import Titta, gaze_pixels, get_eyes_to_use, get_validation_summary, stimulus_info
from titta.calibration import AnimatedDisplay
from titta.lsl import Receiver, Sender, get_streams

DUMMY = False                   # True: use the mouse instead of an eye tracker. Its gaze is not sent to the others
REFRESH_RATE = 60               # of the screen, in Hz. This is checked
TIMEOUT = 300                   # seconds, for each time that this waits
MAX_SEARCH_TIME = 20            # seconds
SHOW_OWN_GAZE = True
FILTER_GAZE = True
SAVE_SCREENSHOTS = True         # every second
FOLDER = Path(__file__).parents[3] / 'demo_experiments/LSL'
FACE_FILE, SEARCH_FILE = FOLDER / 'wally_face.jpg', FOLDER / 'wally_search.png'
WALLY_POSITION = 965, 74        # in the picture, in pixels from its top left
COLORS = [(240, 163, 255), (0, 117, 220), (153, 63, 0), (76, 0, 92), (25, 25, 25), (0, 92, 49), (43, 206, 72), (255, 204, 153),
          (128, 128, 128), (148, 255, 181), (143, 124, 0), (157, 204, 0), (194, 0, 136), (0, 51, 128), (255, 164, 5)]


class Participant:
    """Someone whose gaze is shown: the one at this computer, or one at another computer."""

    def __init__(self, name, source, eyes, color, radius):
        self.name = name
        self.source = source            # the buffer of the eye tracker, or a Receiver
        self.is_local = name == 'local'
        self.eyes = np.array(eyes, bool)
        self.show = True
        self._filter = OlssonFilter() if FILTER_GAZE else None
        self._last = 0
        self._circle = visual.Circle(win, radius, lineWidth=5, lineColor=color, fillColor=None, colorSpace='rgb255')

    def draw(self):
        """Draw the most recent gaze. Returns the message to store about it, or None if there is no new gaze."""
        # Only look at the data. They stay in the buffer, to be saved at the end
        if self.is_local:
            gaze = self.source.peek_time_range('gaze', self._last + 1)
            times = gaze.system_time_stamp
        else:
            gaze = self.source.peek_time_range(self._last + 1)
            times = gaze.local_system_time_stamp        # the time on this computer
        if not len(times):
            return None
        self._last = int(times[-1])
        positions, _, _ = gaze_pixels(gaze, win.size, get_eyes_to_use(self.eyes))
        x, y = positions[-1]
        if self._filter:
            for t, position in zip(times / 1000, positions):
                x, y = self._filter.add(t, position)
        if not np.isfinite([x, y]).all():
            return None
        self._circle.pos = x - win.size[0] / 2, win.size[1] / 2 - y
        self._circle.draw()
        if self.is_local:
            return f'localsample_{times[-1]}_{x:.2f}_{y:.2f}'
        return f'remotesample_{self.name}_{gaze.remote_system_time_stamp[-1]}_{times[-1]}_{x:.2f}_{y:.2f}'


settings = Titta.get_defaults('Tobii Pro Spectrum')
settings.cal.draw_function = AnimatedDisplay()
tracker = Titta(settings, dummy=DUMMY)
tracker.init()

# Connect with the master
hostname = socket.gethostname()
print('Looking for the master...')
start = time.monotonic()
while not (found := pylsl.resolve_byprop('type', 'Wally_master', 1, .2)):
    check_wait(start, TIMEOUT, 'the master')
if len(found) > 1:
    raise SystemExit('There is more than one master on the network.')
from_master = pylsl.StreamInlet(found[0])
to_master = make_outlet('Wally_client', f'{hostname}_{tracker.serial_number}')
warm_up(to_master, from_master, TIMEOUT)


def wait_for_master(message):
    return wait_for(message, {'master': from_master}, TIMEOUT)['master']


wait_for_master('get_eye_tracker')
to_master.push_sample([f'eye_tracker,{tracker.serial_number},{tracker.address}'])

win = visual.Window(fullscr=True, units='pix', color='gray', multiSample=True, numSamples=4, infoMsg='')
frame_rate = 1 / win.monitorFramePeriod
if abs(frame_rate - REFRESH_RATE) > .05 * REFRESH_RATE:
    raise RuntimeError(f'Expected a refresh rate of {REFRESH_RATE} Hz, but got {frame_rate:.1f} Hz.')
face, picture = (visual.ImageStim(win, file) for file in (FACE_FILE, SEARCH_FILE))
face.pos = 0, win.size[1] / 4
instruction = visual.TextStim(win, 'Press the spacebar as soon as you have found Wally\n\nPlease wait for the experiment to start.',
                              color='white', height=win.size[1] / 30, wrapWidth=win.size[0] / 2)
fixation = [visual.Circle(win, radius, fillColor=color, lineColor=None) for radius, color in ((25, 'black'), (5, 'white'))]

# Calibrate, and tell the master how accurate it is
tracker.calibrate(win)
summary = get_validation_summary(tracker.calibrate_history)
accuracy = {'left': math.nan, 'right': math.nan}
for eye, value, selected in zip(summary.eye, summary.accuracy, summary.selected):
    if selected:
        accuracy[eye] = value
eyes = get_eyes_to_use(tracker)
to_master.push_sample([f"calibration_done,{accuracy['left']:.2f},{accuracy['right']:.2f},{''.join(str(int(e)) for e in eyes)}"])

# The master tells whose gaze to show
others = json.loads(wait_for_master(f'connect_to,{hostname}'))
others = {o['host']: o for o in (others if isinstance(others, list) else [others])}     # MATLAB does not send a list for one

tracker.buffer.start('gaze')
tracker.wait_for('gaze')        # until gaze arrives
sender = None
if not DUMMY:
    sender = Sender(tracker)
    sender.create('gaze')       # starts sending
participants = []
if SHOW_OWN_GAZE:
    participants.append(Participant('local', tracker.buffer, eyes, (255, 0, 0), 25))
start = time.monotonic()
while others:
    check_wait(start, TIMEOUT, f'gaze of {", ".join(others)}')
    for stream in get_streams('gaze', .2):
        if stream.hostname in others:
            other = others.pop(stream.hostname)
            receiver = Receiver(stream.source_id)
            receiver.start()
            color = COLORS[len(participants) % len(COLORS)]
            participants.append(Participant(stream.hostname, receiver, other['calibratedEyes'], color, 50))

face.draw()
instruction.draw()
win.flip()
to_master.push_sample(['ready_to_go'])
wait_for_master('start_exp')

# Fixation point for a second
for frame in range(round(frame_rate)):
    for part in fixation:
        part.draw()
    t = win.flip()
    if frame == 0:
        tracker.send_message('fix on', t)
tracker.send_message('fix off', win.flip())

# Search
is_pressed('space')             # ignore earlier presses
search_time = None
screenshots = 0
for frame in range(round(MAX_SEARCH_TIME * frame_rate)):
    while (message := receive(from_master)) is not None:
        for participant in participants:
            if message == f'disconnect_stream,{participant.name}':      # that participant is done
                participant.source.stop()
                participant.show = False
    picture.draw()
    messages = [participant.draw() for participant in participants if participant.show]
    t = win.flip()
    if frame == 0:
        first = t
        tracker.send_message(f'onset_{SEARCH_FILE.name}', t)
    for message in messages:
        if message:
            tracker.send_message(message, t)
    if SAVE_SCREENSHOTS and t - first >= screenshots + 1:
        win.getMovieFrame()
        screenshots += 1
    if is_pressed('space') and t - first > 1:
        search_time = t - first
        break
t = win.flip()
tracker.send_message(f'offset_{SEARCH_FILE.name}', t)
tracker.send_message('Wally was not found' if search_time is None else f'found Wally after {search_time:.3f} s')
to_master.push_sample([f'search_time,{json.dumps(search_time)}'])

for participant in participants:
    if not participant.is_local:
        participant.source.stop()
if sender:
    sender.close()

# Show where Wally was
position = np.array([WALLY_POSITION[0] - picture.size[0] / 2, picture.size[1] / 2 - WALLY_POSITION[1]])
picture.draw()
visual.Rect(win, 320, 300, pos=position, fillColor='gray', lineColor=None, opacity=.7).draw()
visual.Circle(win, 60, pos=position, lineWidth=10, lineColor='red', fillColor=None).draw()
visual.TextStim(win, 'Here is Wally', pos=position - (0, 110), color='red', height=40, wrapWidth=600).draw()
win.flip()
shown = time.monotonic()

# Save the data of all participants
session = tracker.collect_session_data()
session.expt = {'resolution': win.size, 'stim': [stimulus_info(face), stimulus_info(picture)], 'search_time': search_time}
session.remote = [{'host': p.name, 'calibrated_eyes': p.eyes, 'gaze': p.source.consume_n()} for p in participants if not p.is_local]
file = session.save('./lsl', append_version=True)
if SAVE_SCREENSHOTS:
    for k, image in enumerate(win.movieFrames, 1):
        image.save(f'{Path(file).stem}_{k}.png')
time.sleep(max(0, 5 - (time.monotonic() - shown)))

for participant in participants:
    if not participant.is_local:
        participant.source.close()
tracker.deinit()
win.close()
