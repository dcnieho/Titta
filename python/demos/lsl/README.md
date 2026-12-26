# Experiment with several participants

The participants search for Wally, each at their own computer, and see where the others are looking. Their gaze is sent through the network with the [Lab Streaming Layer (LSL)](https://labstreaminglayer.org/).

| File | Contents |
| --- | --- |
| `client.py` | The experiment. Run it on the computer of each participant, which needs an eye tracker |
| `master.py` | Run this on the computer of the operator, which can also be that of a participant |
| `communication.py` | The messages between the computers |
| `gaze_filter.py` | A filter that makes the displayed gaze steadier |

## Running it

All computers have to be in the same network, with a firewall that allows Python to use it. Install the packages on each of them:

```
pip install titta[lsl,psychopy]
```

This demo also uses `pylsl`, which is installed together with PsychoPy. The pictures come from the folder [demo_experiments/LSL](../../../demo_experiments/LSL).

1. Start `master.py`, and then `client.py` on the computers of the participants.
2. The master lists the clients. Press `q` when all are there.
3. The participants are calibrated, and the master shows how accurate each calibration is. The operator can press `c` to continue without those who have not finished.
4. Each client connects to the gaze of the others. Press `g` to start when all are ready.
5. The participants press the spacebar when they have found Wally. The master then shows their search times. Pressing `x` stops waiting for them.

The keys of the master work whichever window is active. Escape stops the master or a client while it waits for the others.

The messages are the same as those of the [MATLAB version](../../../demo_experiments/LSL/README.md), which computers with that version can use to take part in the same experiment. This combination has not been tested yet.

To try the experiment on one computer, start both scripts there, with `DUMMY = True` in `client.py`. The mouse then provides the gaze of that participant, but it is not sent to others.

## The data

Each client saves `lsl.h5`, with its own gaze as in any other recording, and that of the others in `session.remote`:

```python
from titta import load_session

session = load_session('lsl.h5')
for other in session.remote:
    print(other.host, other.calibrated_eyes, other.gaze.local_system_time_stamp)
```

`local_system_time_stamp` is the time of each sample on the clock of the computer that received it, so it can be compared with the timestamps of its own gaze. `remote_system_time_stamp` is the time on the computer that sent it. With `SAVE_SCREENSHOTS`, a picture of the screen is saved for each second.

To plot the gaze of all participants, or make a video of it, put the file in `demo_analysis/data/recordings` and run [lsl_showGaze.py](../../demo_analysis/lsl_showGaze.py).

## Citation

When you use Titta with LSL, please also cite: [Niehorster, D.C. & Nyström, M. (2025). TittaLSL: A toolbox for creating networked eye-tracking experiments in Python and MATLAB with Tobii eye trackers. Behavior Research Methods](https://doi.org/10.3758/s13428-025-02714-2).
