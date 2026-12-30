"""Follow a moving dot with the eyes, and plot gaze and the position of the dot at the end. The plot needs matplotlib."""
import matplotlib.pyplot as plt
import numpy as np
from psychopy import visual

from titta import Titta, gaze_pixels
from titta.calibration import AnimatedDisplay

DUMMY = False                       # True: use the mouse instead of an eye tracker. There is then no calibration
REFRESH_RATE = 60                   # of the screen, in Hz. This is checked
FIXATION_TIME = 1.2                 # seconds that the dot stands still at the start
PURSUIT_TIME = 4                    # seconds that it moves
FREQUENCY = .375                    # of the vertical movement, in Hz
RANGE = .1, .9                      # of the movement, as a fraction of the screen
PHASE = -np.pi / 2

settings = Titta.get_defaults('Tobii Pro Spectrum')
settings.cal.draw_function = AnimatedDisplay()
tracker = Titta(settings, dummy=DUMMY)
tracker.init()

win = visual.Window(fullscr=True, units='pix', color='gray', multiSample=True, numSamples=4, infoMsg='')
frame_rate = 1 / win.monitorFramePeriod
if abs(frame_rate - REFRESH_RATE) > .05 * REFRESH_RATE:
    raise RuntimeError(f'Expected a refresh rate of {REFRESH_RATE} Hz, but got {frame_rate:.1f} Hz.')
tracker.calibrate(win)

# Where the dot is in each frame, in pixels from the top left of the screen as gaze is
width, height = win.size
n = round(PURSUIT_TIME * frame_rate)
time = np.arange(n) / frame_rate
x = np.linspace(*RANGE, n) * width
y = (np.mean(RANGE) + np.diff(RANGE) / 2 * np.sin(2 * np.pi * FREQUENCY * time + PHASE)) * height
# PsychoPy positions are from the center of the screen, with y upward
positions = np.column_stack([x - width / 2, height / 2 - y])

dot = visual.Circle(win, width / 320, fillColor='black', lineColor=None)
fixation = [visual.Circle(win, radius, pos=positions[0], fillColor=color, lineColor=None)
            for radius, color in ((width / 200, 'black'), (width / 500, 'white'))]

tracker.buffer.start('gaze')
tracker.wait_for('gaze')        # until gaze arrives

frames = []     # time, and position of the dot
for frame in range(round(FIXATION_TIME * frame_rate)):
    for part in fixation:
        part.draw()
    t = win.flip()
    if frame == 0:
        frames.append((tracker.send_message(f'FIX ON ({x[0]:.1f},{y[0]:.1f})', t), x[0], y[0]))
for frame in range(n):
    dot.pos = positions[frame]
    dot.draw()
    t = win.flip()
    frames.append((tracker.send_message(f'PURSUIT AT ({x[frame]:.1f},{y[frame]:.1f})', t), x[frame], y[frame]))
end = tracker.send_message('STIM OFF', win.flip())      # send_message returns the time that it stored

session = tracker.collect_session_data()    # this also stops the recording
session.expt = {'resolution': win.size, 'stim': {'t': time, 'x': x, 'y': y}}
session.save('./smooth_pursuit', append_version=True)
tracker.deinit()
win.close()

# Plot the part of the recording during which the dot was shown
gaze = session.data.gaze
_, left, right = gaze_pixels(gaze, (width, height), session)        # only uses the calibrated eyes
start = frames[0][0]
during = (gaze.system_time_stamp >= start) & (gaze.system_time_stamp <= end)
gaze_time = (gaze.system_time_stamp[during] - start) / 1000
frames = np.array([*frames, (end, *frames[-1][1:])], float)
fig, axes = plt.subplots(2, sharex=True, figsize=(12, 7))
for k, (ax, name) in enumerate(zip(axes, ('Horizontal', 'Vertical'))):
    # The screen shows each position until the next frame
    ax.step((frames[:, 0] - start) / 1000, frames[:, 1 + k], 'k', where='post', label='dot')
    for eye, position, color in (('left', left, '#ff7f00'), ('right', right, '#005fbf')):
        if np.isfinite(position[during]).any():
            ax.plot(gaze_time, position[during, k], color=color, label=f'{eye} eye')
    ax.set(ylabel=f'{name} position (pixels)', ylim=(0, (width, height)[k]))
axes[0].legend()
axes[1].set(xlabel='Time (ms)', xlim=(0, (end - start) / 1000))
plt.show()
