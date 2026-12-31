# Titta for Python

Titta runs experiments with Tobii eye trackers in Python, with stimuli shown by [PsychoPy](https://www.psychopy.org/). It is the Python version of [Titta for MATLAB](https://github.com/dcnieho/Titta), and both read each other's recordings.

This version is under development. It connects to an eye tracker, calibrates, records gaze, eye images, external signals and messages, saves and loads recordings, and works together with Tobii Pro Lab. Example scripts analyze the recordings.

- [Demos](demos/README.md) to start your own experiment from
- [Analysis scripts](demo_analysis/README.md)
- [Changes from version 2](CHANGES_FROM_VERSION_2.md), if you have scripts for it

## Installation

```
pip install titta
```

This also installs [TittaPy](https://pypi.org/project/TittaPy/), which contains the Tobii Pro SDK. Python 3.10 or newer is needed. Some parts need more packages, which you can install with for example `pip install titta[psychopy,analysis]`:

| Name | For |
| --- | --- |
| `psychopy` | Showing stimuli and calibrating. Not needed if you installed PsychoPy already |
| `analysis` | Analyzing recordings |
| `prolab` | Recording with Tobii Pro Lab |
| `lsl` | Sending and receiving gaze through the network |
| `reward` | Rewards during the advanced calibration |

If you use the standalone version of PsychoPy, install these in PsychoPy's own Python. On Windows, open a command prompt as administrator in the folder where PsychoPy is installed, and run `python.exe -m pip install titta`.

## Recording

```python
from psychopy import visual
from titta import Titta

settings = Titta.get_defaults('Tobii Pro Spectrum')
settings.freq = 600

win = visual.Window(fullscr=True, units='pix', infoMsg='')
stimulus = visual.ImageStim(win, 'image.png')

tracker = Titta(settings)
tracker.init()                              # connect
tracker.calibrate(win)
tracker.buffer.start('gaze')
tracker.wait_for('gaze')

stimulus.draw()
t = win.flip()
tracker.send_message('STIM ON image', t)

session = tracker.collect_session_data()    # before deinit()
session.save('recordings/subj1', append_version=True)

tracker.deinit()                            # disconnect
```

`Titta` can also be used in a `with` statement, which calls `init()` at the start and `deinit()` at the end, also after an error:

```python
with Titta(settings) as tracker:
    tracker.calibrate(win)
    tracker.buffer.start('gaze')
    tracker.wait_for('gaze')
    ...
    session = tracker.collect_session_data()    # before the end of the with block

session.save('recordings/subj1', append_version=True)
```

`calibrate` first shows the position of the participant's head, then calibrates, validates, and shows the results. Give it a pair of windows, `tracker.calibrate((win, operator_win))`, to show the controls, live gaze and eye images to an operator on a second screen. If the operator stops with shift-escape, it raises `titta.CalibrationAborted`.

Use `Titta(settings, dummy=True)` to try an experiment without an eye tracker. The mouse then provides the gaze.

Times that you give to `send_message` are in seconds on the clock of the flips, as `win.flip()` returns them. For other times:

- For something that happens now, leave out the time: `tracker.send_message('response')`.
- Do not use `core.getTime()`. PsychoPy can use another clock for the flips, and does so in each experiment that is made with Builder. The two then differ by seconds. If you need the current time on the clock of the flips, use `logging.defaultClock.getTime()`, after `from psychopy import logging`.
- `key.tDown` of a key press is on another clock. Use `titta.time.from_ptb(key.tDown)`.
- Do not use times from a clock that you made yourself, such as `core.Clock()`. Titta does not know when it was last reset.

Timestamps in the data are whole microseconds on the clock of the Tobii SDK, and so are the time ranges of `tracker.buffer`. To get the gaze after a flip, use `tracker.buffer.peek_time_range('gaze', titta.time.to_system_time(t))`.

`tracker.buffer` gives access to all data while it is recorded. Its methods that start with `peek` leave the data in place, and those that start with `consume` remove them. The other streams are `eye_openness`, `eye_image`, `external_signal`, `time_sync`, `positioning` and `notification`. See `help(titta.sdk.EyeTracker)`.

To show the operator where the participant looks during a trial, draw the most recent gaze on the second screen:

```python
from titta.ui import draw_live_gaze

gaze = tracker.buffer.peek_n('gaze', round(.5 * tracker.frequency))
operator_stimulus.draw()
draw_live_gaze(operator_win, gaze, .5, resolution=win.size)     # the last half second
operator_win.flip()
```

[experiment_two_screens.py](demos/experiment_two_screens.py) shows how to do this without affecting the timing of the stimuli.

### Settings

What `Titta.get_defaults` returns has all settings. For example, `settings.cal` has those of the calibration, and `settings.ui` those for how everything looks. They are listed with their defaults in [settings.py](src/titta/settings.py). The [main readme](../readme.md#supported-options) describes each of them under its MATLAB name, so that `settings.cal.autoPace` there is `settings.cal.auto_pace` in Python. To change settings after connecting, change what `tracker.get_options()` returns and pass it to `tracker.set_options()`.

## Advanced calibration

For participants who cannot follow instructions, such as infants and animals, the operator can decide which point is shown when, and immediately sees the result. This always needs a second window for the operator:

```python
win = visual.Window(fullscr=True, screen=1, units='pix', infoMsg='')
operator_win = visual.Window(fullscr=True, screen=0, units='pix', infoMsg='')

tracker = Titta(settings)
tracker.init()
calibration = tracker.calibrate_advanced((win, operator_win))
```

Click a point or press its number to show it and collect data, and do the same with shift held down to discard its data. Then press enter to calibrate, `m` to change to validation, and space to continue. All keys are listed in `help(Titta.calibrate_advanced)`. To load an earlier calibration, use `tracker.calibrate_advanced((win, operator_win), previous=calibration)`.

### Controllers

A controller takes over from the operator, for example to reward an animal for looking at the screen. The operator switches it on and off with the button `auto`, and can step in at any time. Titta comes with two, in `titta.calibration`:

- `MultiStepController` shows several points at once, and collects data for the one that the participant looks at. The points are divided into steps. With `cal_after_each_step=True`, it computes a calibration after each step, so that the gaze is more accurate in the next.
- `NonHumanPrimateController` trains the participant to look at the screen and then at a video that gets smaller, and then calibrates and validates with videos. It was designed for nonhuman primates.

```python
from titta.calibration import MultiStepController, MultiTargetDisplay
from titta.reward import RewardProvider

display = MultiTargetDisplay()
settings.advcal.draw_function = display     # before making the Titta object
...
controller = MultiStepController(tracker, display, win.size, RewardProvider())
controller.set_cal_points([[3], [1, 5], [2, 4]])    # the point numbers of each step
tracker.calibrate_advanced((win, operator_win), controller=controller)
```

`RewardProvider` only prints when it would give a reward. `JuicePumper` switches a pump through a serial port, and needs `pip install titta[reward]`. For another device, make a subclass of `RewardProvider` with your own `dispense(on)` method. All settings of the controllers are described in their `help()`.

These controllers are also examples for making your own: any object with the methods described in `help(titta.Controller)` can be passed as `controller`. To try how one reacts to gaze that was recorded before, call its `advance` method with a `titta.calibration.GazeFrame` for each frame.

## Calibration displays

By default, calibration points are simple fixation points. Titta also comes with displays that show something else, in `titta.calibration`:

| Class | Shows |
| --- | --- |
| `AnimatedDisplay` | A fixation point that moves from point to point, shrinks when it arrives, and pulsates until the point is done |
| `ImageDisplay` | A picture, or a sequence of pictures such as an animated GIF |
| `VideoDisplay` | Videos, one after the other |
| `MultiTargetDisplay` | Several points at once, of which one pulsates. For use with `MultiStepController` |

```python
from titta.calibration import AnimatedDisplay

settings.cal.draw_function = AnimatedDisplay(move_time=1)   # for the advanced calibration: settings.advcal.draw_function
```

Their settings are described in their `help()`. The folder [demos](demos) has an example of each. You can use them as they are in your experiments, change what they draw in a subclass, or read their code as an example for a display of your own.

### Your own calibration display

You can show anything else, such as a moving target, a picture or a video, by providing your own function or object in `settings.cal.draw_function`. For example, a dot that shrinks at each point:

```python
from psychopy import core, visual

class ShrinkingDot:
    def __init__(self, win, duration=.5):
        self.dot = visual.Circle(win, units='pix', fillColor='white', lineColor=None)
        self.duration = duration
        self.clock = core.Clock()

    def __call__(self, win, command, point_id, pos, tick, stage):
        if command in ('sequence_cleanup', 'full_cleanup'):
            return
        if command in ('new', 'redo'):
            self.clock.reset()
        progress = min(self.clock.getTime() / self.duration, 1)
        self.dot.pos = pos
        self.dot.radius = 30 - 25 * progress
        self.dot.draw()
        return progress == 1    # collect data once the dot is small

settings.cal.draw_function = ShrinkingDot(win)
```

For the advanced calibration, use `settings.advcal.draw_function`. Set this before making the `Titta` object, or use `tracker.set_options`. It is called for every frame of the participant's screen, after the background is filled, and only draws. Titta flips the window.

| Argument | Contents |
| --- | --- |
| `win` | The window of the participant |
| `command` | `'new'`: first frame of a point. `'draw'`: next frames. `'redo'`: the operator wants to start over with this point. `'sequence_cleanup'`: the next point does not follow on from the last one, so do not move there from it. `'full_cleanup'`: calibration or validation ended or was stopped, so release what is no longer needed. This can come more than once, and points can follow later |
| `point_id` | Number of the point: its row in `point_pos`, counted from 1. `None` when cleaning up |
| `pos` | Position (x, y) in pixels from the center of the window, with y upward. For PsychoPy stimuli, use `units='pix'`. `None` when cleaning up |
| `tick` | Number of the frame, which keeps counting from calibration to validation. `None` when cleaning up |
| `stage` | `'cal'` or `'val'`. `None` when cleaning up |

It returns `True` if data collection for the point may start, and `False` as long as the participant cannot look at it yet, for example because it is still moving. What it returns when cleaning up is not used.

In the advanced calibration, a controller can also draw in the window of the participant. Give your object the attribute `covers_window = True` to hide that while a point is shown. A function that you provide draws on top of it.

## Tobii Pro Lab

With `titta.prolab`, PsychoPy shows the stimuli while [Tobii Pro Lab](https://www.tobiipro.com/product-listing/tobii-pro-lab/) records, so that the recording can be replayed and analyzed there. Titta tells Pro Lab which image or video was on the screen, where and when. Install it with `pip install titta[prolab]`.

In Pro Lab, open an External Presenter project and go to the Record tab, where the button of the external presenter should say that it is not connected. Then:

```python
from titta.prolab import TalkToProLab, media_position

prolab = TalkToProLab('my project')
prolab.create_participant('subject 1', allow_existing=True)
image_id = prolab.upload_media('image.png', 'image')

tracker.calibrate(win)                      # Pro Lab does not calibrate

prolab.start_recording('recording 1', *win.size)
stimulus.draw()
start = win.flip()
core.wait(4)
end = win.flip()
prolab.send_stimulus_event(image_id, start, end, position=media_position(stimulus))
prolab.send_custom_event('answer', 'left')
prolab.stop_recording()

prolab.finalize_recording()                 # then confirm in Pro Lab
prolab.close()
```

- Every call waits for a response of Pro Lab. Upload media before the experiment, and send events between trials, with the times of the flips.
- Without an end time, a stimulus lasts until the next one. The last one needs an end time. Stimuli cannot overlap, and periods without a stimulus are filled with a small black image.
- Areas of interest can be added to images and videos with `attach_aoi_to_image` and `attach_aoi_to_video`.
- If Pro Lab runs on another computer, use `TalkToProLab('my project', '192.168.1.2')` with the address of that computer. The clocks of both computers are then synchronized each time that it is needed when you send an event, so send some regularly.
- `TalkToProLab('my project', dummy=True)` works without Pro Lab. It records nothing, but finds mistakes such as overlapping stimuli.

[prolab_integration.py](demos/prolab_integration.py) is a complete example.

## Reading a recording

```python
from titta import load_session

session = load_session('recordings/subj1.h5')
gaze = session.data.gaze
print(gaze.system_time_stamp, gaze.left.gaze_point.on_display_area)
print(session.validation_summary)
table = gaze.to_dataframe()     # needs pandas
```

During a recording, `get_gaze_duration_in_area()` tells for how long the participant looked at a part of the screen, for example to end a trial then. `demos/advanced_calibration_nonhuman_primate.py` uses it.

For the gaze of each sample in pixels, averaged over the eyes that were calibrated, use `average, left, right = titta.gaze_pixels(gaze, resolution, session)`. `session.save_tsv('recordings/subj1')` saves the gaze and messages as text files.

This also reads files saved by Titta 3 for MATLAB. The contents of the files are described in [HDF5_FORMAT.md](../HDF5_FORMAT.md).

## Analysis

The scripts in [demo_analysis](demo_analysis/README.md) report data quality, classify fixations, draw scan paths, heatmaps and gaze videos, and find out which areas of interest were looked at. They also read recordings of version 2. The functions that they use are in `titta.analysis`.

## Sharing gaze between computers

`titta.lsl` sends the data of an eye tracker to other computers with the [Lab Streaming Layer](https://labstreaminglayer.org/), and receives those of others:

```python
from titta.lsl import Receiver, Sender, get_streams

sender = Sender(tracker)
sender.create('gaze')           # starts sending

stream = get_streams('gaze')[0]
receiver = Receiver(stream.source_id)
receiver.start()
gaze = receiver.peek_n(1)       # as tracker.buffer does for the local eye tracker
receiver.close()
sender.close()
```

[demos/lsl](demos/lsl/README.md) is an experiment in which participants see where the others look.

## Citation

Please cite: [Niehorster, D.C., Andersson, R. & Nyström, M. (2020). Titta: A toolbox for creating PsychToolbox and Psychopy experiments with Tobii eye trackers. Behavior Research Methods](https://doi.org/10.3758/s13428-020-01358-8).

When you use the advanced calibration, please also cite: [Niehorster, D.C., Whitham, W., Lake, B.R., Schapiro, S.J., Andolina, I.M. & Yorzinski, J.L. (2024). Enhancing eye tracking for nonhuman primates and other subjects unable to follow instructions: Adaptive calibration and validation of Tobii eye trackers with the Titta toolbox. Behavior Research Methods](https://doi.org/10.3758/s13428-024-02540-y).

When you use `titta.lsl`, please also cite: [Niehorster, D.C. & Nyström, M. (2025). TittaLSL: A toolbox for creating networked eye-tracking experiments in Python and MATLAB with Tobii eye trackers. Behavior Research Methods](https://doi.org/10.3758/s13428-025-02714-2).
