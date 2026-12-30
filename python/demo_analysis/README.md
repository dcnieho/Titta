# Analyzing recordings

These scripts analyze recordings of Titta: data quality, fixations, scan paths, areas of interest and heatmaps. They read the `.h5` files of Titta for Python, of Titta 3 for MATLAB, and of version 2 of Titta for Python. The functions that do the work are in `titta.analysis`, so you can also use these in scripts of your own.

Install the packages that they need with `pip install titta[analysis]`.

## Folders

| Folder | Contents |
| --- | --- |
| `data/recordings` | Put your recordings here. The name of a file is used as the name of the participant |
| `stimuli` | The images that were shown, with the names that they had in the experiment. Images that are not here are taken from where they were during the experiment, except by `d_drawAOIs.py` |
| `AOIs` | Areas of interest, see [below](#areas-of-interest) |
| `results` | What the scripts make |

To analyze another folder with the same layout, give it on the command line, for example `python b_detFix.py C:\my_study`.

## Scripts

Run `b_detFix.py` before the scripts that need fixations. Each script has its options at the top.

| Script | Makes | Needs fixations |
| --- | --- | --- |
| `a_ophakker.py` | Text files with the gaze and messages of each trial, for use in other programs. Also copies the stimuli to `stimuli` | |
| `a_validationAccuracy.py` | A table with the accuracy, precision and data loss of each recording, as measured in the validation | |
| `a_showValidation.py` | Pictures of the gaze during the validation, and optionally the calibration | |
| `a_trialDataQuality.py` | A table with the missing and invalid samples of each trial | |
| `b_detFix.py` | `results/allfixations.txt`, with the fixations of all trials, classified with [I2MC](https://doi.org/10.3758/s13428-016-0822-1) | |
| `c_showFix.py` | Plots of gaze and fixations over time, one trial after the other | yes |
| `c_scanpath.py` | Pictures of the scan paths | yes |
| `c_gazeVideo.py` | Videos of the gaze on the stimulus | optional |
| `d_drawAOIs.py` | Pictures of the areas of interest on the stimuli, to check them | |
| `d_AOIfix.py` | A table with the area of interest of each fixation | yes |
| `d_heatmap.py` | A heatmap for each stimulus | unless made from samples |
| `d_heatmapVideo.py` | A video with a heatmap for each stimulus | optional |
| `lsl_showGaze.py` | The gaze of all participants of the [networked experiment](../demos/lsl/README.md) | |

To use another algorithm for fixations, write a file `results/allfixations.txt` with the same columns, and the other scripts will use that. It must contain each trial: for one without fixations, write a row with only `Subject`, `RunNr` and `Stimulus`. When you add recordings, run `b_detFix.py` again.

## Your own experiment

The scripts find trials by their messages. The messages of the demos are recognized: `STIM ON: image.png` and `STIM OFF: image.png` when an image appears and disappears, and `FIX ON` for a fixation point before it. If yours are different, fill in what they look like at `MESSAGES` in [load_recording.py](load_recording.py).

The scripts also need the resolution of the screen, and where on the screen the stimuli were. Store both with the recording, as the demos do:

```python
from titta import stimulus_info

session = tracker.collect_session_data()
session.expt = {'resolution': win.size, 'stim': [stimulus_info(image) for image in images]}
session.save('recordings/subj1', append_version=True)
```

For recordings that do not have this, fill in these options in [load_recording.py](load_recording.py):

| Option | When to use it |
| --- | --- |
| `RESOLUTION` | The recording does not contain the resolution of the screen, such as all recordings of version 2 |
| `STIMULUS_RECT` | The recording does not contain where the stimuli were, and they did not fill the screen |
| `SCREEN_SIZE` | The recording does not contain the size of the screen, such as those that were made without an eye tracker |

If your recordings differ in these, analyze them in separate folders.

## Areas of interest

The areas for a stimulus are in a folder with the name of its file, for example `AOIs/im1.jpeg`. The examples there are for the pictures of the demos. To make them:

1. Open the image in a graphics program such as GIMP, Photoshop or Paint.
2. Make everything inside the area white, and everything else black. An area can have any shape, and can consist of several parts. An easy way is to draw each area in its own layer, and export the layers one by one.
3. Save it as a `.png` file, not as `.jpg`. It must have the size of the original image. The name of the file is the name of the area, for example `tree.png`.

Avoid overlap. If a fixation is in several areas, `results/AOIfixations.tsv` has a row for each of them.

## Recordings of version 2

Copy the `.json` file of a recording too, as it contains the size of the screen. Fill in `RESOLUTION` in [load_recording.py](load_recording.py). `a_showValidation.py` cannot draw these recordings, as they do not contain the gaze of the validation.

Version 2 used other formulas for accuracy and precision. Do not compare those values with the ones of version 3. The column `Titta version` in `results/validation_metrics.tsv` tells which formulas were used.

## Differences from the MATLAB scripts

- Recordings go in `data/recordings`, not `data/mat`. The scripts do not read `.mat` files. In MATLAB, save recordings with `saveDataToHDF5`.
- All fixations are in one file, `results/allfixations.txt`, and those in areas of interest in `results/AOIfixations.tsv`.
- A trial without fixations has a row with only `Subject`, `RunNr` and `Stimulus` in `results/allfixations.txt`. In MATLAB, it has a file in `data/fixDet`, but no row in the text file.
- Only `a_ophakker.py` writes text files with samples. The other scripts read the recordings themselves.
