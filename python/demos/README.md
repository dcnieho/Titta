# Demos

Copy one of these scripts to start your own experiment. `minimal.py` is the shortest, and `experiment.py` shows everything that is commonly needed.

| Script | Shows |
| --- | --- |
| `minimal.py` | The shortest complete experiment |
| `experiment.py` | Storing how the calibration went, calibrating one eye after the other, recording eye images, and saving a description of the stimuli |
| `experiment_two_screens.py` | A second screen for the operator, with live gaze of the participant |
| `experiment_colors.py` | Changing the colors of the calibration interface |
| `calibration_images.py`, `calibration_videos.py` | Calibrating with animated pictures or videos |
| `calibration_own_display.py` | Calibrating with a display of your own |
| `advanced_calibration.py` | Calibration by the operator, for participants who cannot follow instructions |
| `advanced_calibration_auto.py`, `advanced_calibration_nonhuman_primate.py` | The same, with a controller that calibrates automatically |
| `smooth_pursuit.py` | A moving stimulus |
| `breakout.py` | A game that is played with the eyes |
| `antisaccade.py` | A standard pro- and antisaccade task, optionally recorded with Tobii Pro Lab |
| `prolab_integration.py` | Recording with Tobii Pro Lab |
| `replay_gaze.py` | Playing back a recording as if it comes from an eye tracker |
| [`lsl`](lsl/README.md) | An experiment with several participants, who see where the others look |

## Running a demo

1. Install Titta as described in the [readme](../README.md#installation).
2. Get this folder from the [repository](https://github.com/dcnieho/Titta). Also get the folder `demo_experiments` and keep the two next to each other as in the repository, as many demos use its pictures.
3. Fill in your eye tracker in the script, at `Titta.get_defaults`. The names of the models are in [the main readme](../../readme.md#usage).
4. Fill in the refresh rate of your screen at `REFRESH_RATE`, if the script has that option.
5. Run the script. To try it without an eye tracker, set `DUMMY = True` where there is that option. The mouse then provides the gaze, and there is no calibration.

Shift-escape stops the calibration, and with it the demo.

The data are saved in the current folder. The scripts in [demo_analysis](../demo_analysis/README.md) analyze them.

## Timing

Most demos show a stimulus for a number of frames. How many depends on the refresh rate of the screen, which PsychoPy measures when it opens a window. If it does not get a consistent result, it assumes 60 Hz without raising an error, and stimuli on a faster screen would then be shown too briefly. The demos therefore stop if the refresh rate differs more than 5% from `REFRESH_RATE`. If the rate that you filled in is right, close other programs and try again.
