"""Play back the gaze of a recording as if it came from an eye tracker, to develop or test an experiment.

Give the file on the command line, or choose one. It can come from Titta for Python or for MATLAB. The samples arrive
with their original intervals and the current time, and have everything that was recorded, such as pupil size.

To use this in an experiment of your own, make the tracker with Titta(settings, dummy=True). After tracker.init(), set
tracker.buffer.replay_gaze, before starting the gaze stream.
"""
import sys
import time

import matplotlib.pyplot as plt
from psychopy import gui

from titta import Titta, gaze_pixels, get_eyes_to_use, load_session

DURATION = 5    # seconds, at most

if len(sys.argv) > 1:
    file = sys.argv[1]
else:
    files = gui.fileOpenDlg(prompt='Select a recording', allowed='Titta recordings (*.h5)')
    if not files:
        sys.exit()
    file = files[0]
recording = load_session(file)
times = recording.data.gaze.system_time_stamp
if not len(times):
    sys.exit('There is no gaze in this recording.')

tracker = Titta('Tobii Pro Spectrum', dummy=True)
tracker.init()
tracker.buffer.replay_gaze = recording.data.gaze    # instead of the mouse
tracker.buffer.start('gaze')
time.sleep(min(DURATION, (times[-1] - times[0]) / 1e6))     # the trials of an experiment would come here
tracker.buffer.stop('gaze')
gaze = tracker.buffer.consume_n('gaze')
tracker.deinit()

# Use the eyes that were calibrated at that moment in the recording
original_times = gaze.system_time_stamp - gaze.system_time_stamp[0] + times[0]
eyes = get_eyes_to_use(recording, original_times)
_, left, right = gaze_pixels(gaze, (1, 1), eyes)
for name, position in (('left eye', left), ('right eye', right)):
    plt.plot(*position.T, '.', label=name)
plt.axis([0, 1, 1, 0])
plt.xlabel('Horizontal position')
plt.ylabel('Vertical position')
plt.title(f'{len(times)} samples in the recording, {len(gaze.system_time_stamp)} played back')
plt.legend()
plt.show()
