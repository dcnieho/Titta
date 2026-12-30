# Changes from version 2

Version 3 of Titta for Python is a new implementation, based on Titta for MATLAB. Scripts for version 2 have to be adapted. To keep using version 2 for a running study, install it with `pip install "titta<3"`.

This page lists what to change in your scripts. [experiment.py](demos/experiment.py) is a complete example, and the [readme](README.md) explains each part.

## An example

```python
# Version 2                                                 # Version 3
from titta import Titta                                     from titta import Titta

settings = Titta.get_defaults('Tobii Pro Spectrum')         settings = Titta.get_defaults('Tobii Pro Spectrum')
settings.FILENAME = 'subj1'
settings.SAMPLING_RATE = 600                                settings.freq = 600
settings.N_CAL_TARGETS = 5

tracker = Titta.Connect(settings)                           tracker = Titta(settings)
tracker.init()                                              tracker.init()
tracker.calibrate(win)                                      tracker.calibrate(win)
tracker.start_recording(gaze=True)                          tracker.buffer.start('gaze')
                                                            tracker.wait_for('gaze')
image.draw()                                                image.draw()
win.flip()                                                  t = win.flip()
tracker.send_message('onset_im1.jpeg')                      tracker.send_message('STIM ON: im1.jpeg', t)
tracker.stop_recording(gaze=True)                           tracker.buffer.stop('gaze')
tracker.save_data()                                         session = tracker.collect_session_data()
                                                            session.save('./subj1', append_version=True)
                                                            tracker.deinit()
```

## Functions

| Version 2 | Version 3 |
| --- | --- |
| `Titta.Connect(settings)` | `Titta(settings)` |
| `tracker.set_dummy_mode()` | `Titta(settings, dummy=True)` |
| `tracker.calibrate(win, win_operator=operator_win)` | `tracker.calibrate((win, operator_win))` |
| `tracker.calibrate(win, eye='left', calibration_number='first')`, then `eye='right', calibration_number='second'` | `tracker.calibrate(win, 'left', flag=1)`, then `tracker.calibrate(win, 'right', flag=2)` |
| `tracker.start_recording(gaze=True, eye_image=True)` | `tracker.buffer.start('gaze')` and `tracker.buffer.start('eye_image')` |
| `start_recording(..., block_until_data_available=True)` | `tracker.wait_for('gaze')` after starting |
| `tracker.stop_recording(gaze=True)` | `tracker.buffer.stop('gaze')` |
| `tracker.save_data('subj1')` | `tracker.collect_session_data().save('./subj1', append_version=True)`. The file name must contain a folder. Without `append_version`, an existing file is replaced |
| `tracker.calibration_history()` | `tracker.calibrate_history` for all details, or `titta.get_validation_summary(tracker.calibrate_history)` for a table |
| `tracker.system_info()` | `tracker.system_info` |
| `tracker.get_sample_rate()`, `tracker.set_sample_rate(600)` | `tracker.frequency`, `tracker.frequency = 600` |
| `tracker.get_system_time_stamp()` | `titta.time.now()` |
| `tracker.buffer.peek_N`, `consume_N` | `tracker.buffer.peek_n`, `consume_n` |
| `sample['left_gaze_point_on_display_area_x']` | `sample.left.gaze_point.on_display_area[:, 0]` |
| `pd.read_hdf('subj1.h5', 'gaze')` | `titta.load_session('subj1.h5').data.gaze.to_dataframe()` |

- Call `tracker.deinit()` at the end. Collect and save the data before that.
- When the operator stops the calibration, it raises `titta.CalibrationAborted`, and no longer ends Python. You can thus still save the data.
- **The time of `send_message` is now in seconds**, as `win.flip()` returns it. In version 2, it was in microseconds. Always give the time of the flip for messages about stimuli. Without a time, the message gets the time at which `send_message` is called.

## Settings

All settings and their defaults are in [settings.py](src/titta/settings.py). A setting that does not exist now raises an error.

| Version 2 | Version 3 |
| --- | --- |
| `FILENAME`, `DATA_STORAGE_PATH` | None. Give the name when you save |
| `SAMPLING_RATE` | `freq` |
| `TRACKING_MODE` | `tracking_mode` |
| `TRACKER_ADDRESS` | `tracker.init(address)`, or `serial_number` to choose one of several eye trackers |
| `N_CAL_TARGETS`, `CAL_TARGETS` | `cal.point_pos`, with the positions of the points that are used. `titta.get_cal_val_points('calibration', 9)` gives nine points |
| `VAL_POS_TOBII` | `val.point_pos` |
| `AUTO_PACE` | `cal.auto_pace` |
| `PACING_INTERVAL` | `cal.pace_duration` and `val.pace_duration` |
| `CAL_TARGET`, `ANIMATE_CALIBRATION`, `MOVE_TARGET_DURATION` | `cal.draw_function`, for example `AnimatedDisplay(move_time=.5)`. See [calibration displays](README.md#calibration-displays). By default, points do not move |
| `RECORD_EYE_IMAGES_DURING_CALIBRATION` | `cal.do_record_eye_images` |
| `HEAD_BOX_CENTER` | `ui.setup.reference_pos`. It is in cm instead of mm, and relative to the center of the screen |
| `graphics` | `ui`, with a group for each screen and for the buttons. Colors are from 0 to 255 |
| `DEBUG` | None |

## Tobii Pro Lab

Use `from titta.prolab import TalkToProLab`. See the [readme](README.md#tobii-pro-lab) for an example.

| Version 2 | Version 3 |
| --- | --- |
| `TalkToProLab(project_name=..., dummy_mode=True)` | `TalkToProLab(project_name, dummy=True)` |
| `add_participant` | `create_participant` |
| `upload_media(file, 'image')` | `upload_media(file, name)`, where you choose the name |
| `add_aois_to_image`, `add_aois_to_video` | `attach_aoi_to_image`, `attach_aoi_to_video` |
| `start_recording(name, participant_id, width, height)` | `start_recording(name, width, height)`, after `create_participant`. Version 2 told Pro Lab that the screen has a latency of 10 ms. Now it is only told a latency if you give one |
| `send_stimulus_event(recording_id, start, media_id, end_timestamp=end)`, with times in microseconds | `send_stimulus_event(media_id, start, end)`, with times in seconds, as `win.flip()` returns them |
| `send_custom_event(recording_id, time, type, value)` | `send_custom_event(type, value, time)` |
| `finalize_recording(recording_id)` | `finalize_recording()` |
| `disconnect` | `close` |

## Recordings

The `.h5` files have a new format, the same as that of Titta for MATLAB. It is described in [HDF5_FORMAT.md](../HDF5_FORMAT.md). Everything is in one file, so there are no `.json` and `.cal` files next to it.

`titta.load_session` does not read files of version 2. The [analysis scripts](demo_analysis/README.md) do.

**Do not compare the accuracy, precision and data loss of version 2 with those of version 3.** Version 2 computed RMS and STD in another way, took the median instead of the mean for accuracy, and did not count missing samples as data loss.

## New in version 3

- [Advanced calibration](README.md#advanced-calibration), for participants who cannot follow instructions
- Calibration with images, videos or your own display
- Plots of the validation data, and a choice between all calibrations that were made
- A dummy eye tracker that gives data like a real one, and can play back a recording
- Synchronized clocks when Pro Lab runs on another computer
