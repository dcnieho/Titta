[![Downloads](https://static.pepy.tech/badge/tittapy)](https://pepy.tech/project/tittapy)
[![Citation Badge](https://img.shields.io/endpoint?url=https%3A%2F%2Fapi.juleskreuer.eu%2Fcitation-badge.php%3Fshield%26doi%3D10.3758%2Fs13428-020-01358-8&color=blue)](https://scholar.google.com/citations?view_op=view_citation&citation_for_view=uRUYoVgAAAAJ:J_g5lzvAfSwC)
[![DOI](https://img.shields.io/badge/DOI-10.3758%2Fs13428--020--01358--8-blue.svg)](https://doi.org/10.3758/s13428-020-01358-8)

Titta is a toolbox for using eye trackers from Tobii Pro AB with MATLAB or GNU Octave,
specifically offering integration with [PsychToolbox](http://psychtoolbox.org/). A [Python version](#titta-for-python)
that integrates with PsychoPy is being developed in the folder [python](/python). Version 2 for Python is available from
https://github.com/marcus-nystrom/Titta. For a similar toolbox for SMI eye trackers, please see www.github.com/dcnieho/SMITE.

The current repository furthermore offers a C++ wrapper around the Tobii SDK, which is in turn used as a basis for the MATLAB interface `Titta.SDK.EyeTracker` providing MATLAB/Octave with connectivity to the Tobii eye trackers and `TittaPy` (`pip install TittaPy`) for providing Python 3 with the same. This C++ wrapper can be consumed by your own C++ projects as well, or be wrapped for other programming languages (pull requests welcome).

Please cite:
[Niehorster, D.C., Andersson, R. & Nyström, M. (2020). Titta: A toolbox for creating PsychToolbox and Psychopy experiments with Tobii eye trackers. Behavior Research Methods. doi: 10.3758/s13428-020-01358-8](https://doi.org/10.3758/s13428-020-01358-8)

When using the advanced calibration interface ([`Titta.calibrateAdvanced()`](#advanced-calibration)), please also cite the following paper:
[Niehorster, D.C., Whitham, W., Lake, B.R., Schapiro, S.J., Andolina, I.M. & Yorzinski, J.L. (2024). Enhancing eye tracking for nonhuman primates and other subjects unable to follow instructions: Adaptive calibration and validation of Tobii eye trackers with the Titta toolbox. Behavior Research Methods. doi: 10.3758/s13428-024-02540-y](https://doi.org/10.3758/s13428-024-02540-y)

When using [TittaLSL](/wrappers/LSL) for building networked eye-tracking experiments, please also cite the following paper:
[Niehorster, D.C., Nyström, M. (2025). TittaLSL: A toolbox for creating networked eye-tracking experiments in Python and MATLAB with Tobii eye trackers. Behavior Research Methods. doi: 10.3758/s13428-025-02714-2](https://doi.org/10.3758/s13428-025-02714-2)

For questions, bug reports or to check for updates, please visit
www.github.com/dcnieho/Titta.

Titta is licensed under the MIT license. Note that the `tobii_research*.h` header files located in this repository at `wrappers/SDK/deps/include/` carry a different license, please refer to [the Tobii License Agreement](wrappers/SDK/deps/Tobii_Pro_SDLA_for_Research_Use.pdf) for more information.

[`demo_experiments/readmeMinimal.m`](/demo_experiments/readmeMinimal.m) shows a minimal example of using the toolbox's functionality, and the [demo_experiments](/demo_experiments) folder contains various other examples. For documentation of the various data fields in the `.mat` file produced by the demos, see [the Tobii SDK documentation](https://developer.tobiipro.com/commonconcepts.html). Example fixation detection and AOI analysis code [is also included](/demo_analysis). A video demoing the [advanced calibration interface](#advanced-calibration) and its automatic operation mode where user code controls the calibration logic is available here: [https://www.youtube.com/watch?v=THui9tIrM2s](https://www.youtube.com/watch?v=THui9tIrM2s).

Ideally, make sure that the eye tracker is detected and works in the [Tobii Eye Tracker Manager](https://www.tobii.com/products/software/applications-and-developer-kits/tobii-pro-eye-tracker-manager) before trying to use it with Titta. Note also that some of the supported eye trackers require several setup steps before they are ready for use (e.g. do a display setup in Eye Tracker Manager). If these steps have not been performed, Titta will throw strange error messages. On Windows, if the eye tracker shows up in Tobii Eye Tracker Manager, but Titta cannot find it, it might be that a new version of eye tracker manager is required. Tobii has changed how it connects to its currently supported eye trackers, and Titta uses this new method by default. Connecting to the eye tracker now requires installing a small driver, which is provided through an updated version of Eye Tracker Manager.

To run the toolbox, the [Tobii Pro SDK](https://www.tobii.com/products/software/applications-and-developer-kits/tobii-pro-sdk) must be available. Titta for MATLAB and PsychToolbox includes the Tobii Pro SDK dynamic link libraries, so you do not have to install it separately. An up-to-date version of [PsychToolbox](http://psychtoolbox.org/) is recommended.

Only the `Titta.calibrate()` and [`Titta.calibrateAdvanced()`](#advanced-calibration) functions use Psychtoolbox functionality, the rest of the toolbox can be used from MATLAB/Octave without having PsychToolbox installed.

## Supported platforms
Currently the toolbox is only supported on Windows 10/11 (Windows 7 may continue to work but is not tested) and Linux. OSX support may appear if time and hardware availability permit. Given that OSX is not recommended for visual stimulus presentation, this however is low priority.

Only 64-bit MATLAB and GNU Octave are supported. 32-bit MATLAB support was previously available for Windows, but has been discontinued when the Tobii SDK dropped support for 32-bit platforms. The last version of Titta supporting 32-bit Matlab is [available here](https://github.com/dcnieho/Titta/releases/tag/last_32bit_version).

### Octave
Use with Octave requires building the mex files once before fix use, they are not distributed in this repository. Please see the instructions at [MEX wrapper](/wrappers/SDK) subdirectory.

### Windows
Using the newest Psychtoolbox version is recommended for use with both Matlab and GNU Octave. For use with Matlab, at minimum [PsychToolbox version 3.0.16 "Crowning achievement", released on 2020-05-10](https://github.com/Psychtoolbox-3/Psychtoolbox-3/releases/tag/PTB_Beta-2020-05-10_V3.0.16) is required. Titta has been tested on MATLAB version R2022b. To use Titta with GNU Octave at minimum Octave version 7.3 is required, which also entails at minimum [PsychToolbox version 3.0.19, "Virtuality", released on 2023-02-17](https://github.com/Psychtoolbox-3/Psychtoolbox-3/releases/tag/3.0.19.0). The main Titta class, Titta.SDK.EyeTracker and the readme demos have been tested to work on Octave. The breakOut demo does not work due to incomplete classdef support in Octave.

### Linux
Using version [Psychtoolbox 3.0.18.7 release "Experimental Taylor expansion" SP2, released on 2022-04-20](https://github.com/Psychtoolbox-3/Psychtoolbox-3/releases/tag/3.0.18.7) or later is recommended, but at minimum [PsychToolbox version 3.0.16 "Crowning achievement", released on 2020-05-10](https://github.com/Psychtoolbox-3/Psychtoolbox-3/releases/tag/PTB_Beta-2020-05-10_V3.0.16) is required. Titta has been tested on MATLAB version R2022a. GNU Octave support has been tested with Octave versions 6.4 and 7.3. Titta for Linux is currently built on Ubuntu 22.04, which means it doesn not work out of the box on other Ubuntu releases. See [the SDK wrapper readme](/wrappers/SDK/README.md) for more information how to make it work on your platform.

### Mac OSX
OSX is currently not supported, although the SDK MEX file does build succesfully on OSX with the [`makeTittaMex.m`](wrappers/SDK/makeTittaMex.m) script.

## How to acquire
For MATLAB, download the **Titta-MATLAB** ZIP from [Releases](https://github.com/dcnieho/Titta/releases/latest), extract it, and run `addTittaToPath` from the extracted Titta folder. Use the attached distribution ZIP, since GitHub's automatic source archives also contain development files. The ZIP includes the SDK and LSL wrappers for MATLAB on Windows and Linux.

The ZIP includes [MatlabWebSocket](https://github.com/jebej/MatlabWebSocket) for Pro Lab. Install [liblsl-Matlab](https://github.com/labstreaminglayer/liblsl-Matlab) under `demo_experiments/LSL/liblsl_Matlab` for the network demos, and [I2MC](https://github.com/royhessels/I2MC) under `demo_analysis/function_library/I2MC` for fixation classification. Install Psychtoolbox separately for experiments and graphics.

Use `Titta.getVersion()`, `Titta.SDK.getVersion()` and `Titta.LSL.getVersion()` for the MATLAB software versions. The ZIP lists them together with the bundled native libraries in `VERSION.txt`. Maintainers can follow the [release guide](https://github.com/dcnieho/Titta/blob/master/RELEASING.md).

For development, use `git` to download the repository. Alternatively you can download the components separately and place them in the right locations. Here are instructions for these two routes:
1. Using Git
    1. install git from https://git-scm.org if you don't already have it. If you do not
       like using the command line/terminal, consider using a graphical git tool such as
       [SmartGit](https://www.syntevo.com/smartgit/), which is available free for non-commercial use.
    1. Download Titta and its dependencies in one go using the following command:
       `git clone --recurse-submodules -j8 https://github.com/dcnieho/Titta.git`.
    1. Should this not work due to your git version being too old, try executing the
       following commands:
       ```
       git clone https://github.com/dcnieho/Titta.git`
       cd Titta
       git submodule update --init --recursive
       ```
       If you have already cloned Titta but do not have the MatlabWebSocket submodule populated yet,
       issuing the `git submodule update --init --recursive` command will take care of that.
1. Manual download:
    1. First download Titta and place it, unzipped if necessary, in your preferred folder.
    1. Then download MatlabWebSocket (available from https://github.com/jebej/MatlabWebSocket). Download the [currently tested version](https://github.com/jebej/MatlabWebSocket/tree/7454ab1564d3142a643a4d381f67206698abb8d6).
    1. Put the MatlabWebSocket directory inside Titta at the right location:
      `<tittaRootDir>/+TalkToProLab/MatlabWebSocket`).
1. When running on Windows, ensure you have the latest version of the [Microsoft Visual C++ Redistributable for Visual Studio 2015, 2017, 2019 and 2022](https://support.microsoft.com/en-us/help/2977003/the-latest-supported-visual-c-downloads) installed. This is the most likely cause of errors like "The specified module could not be found" when loading the SDK MEX file.

Run `addTittaToPath` from the repository root after installing or updating to the class-folder layout. If you manage the MATLAB path manually, include the repository root even when using only the MEX wrappers. MATLAB resolves the `Titta` class and the `Titta.calibration`, `Titta.SDK`, `Titta.LSL`, `Titta.utils` and `Titta.ui` namespaces from that root. Leave the `@Titta`, `+Titta` and `private` folders themselves off the path.

In scripts that own all open Psychtoolbox windows, use `guard = Titta.ui.displayGuard();` before opening the display. Call `clear guard` on both success and failure to close the windows and restore display preferences.

## Contents
The toolbox consists of multiple parts:

### The `Titta` class
[`@Titta/Titta.m`](@Titta/Titta.m) contains the properties, constructor, destructor, property accessors and grouped method declarations. Each external method has a file of the same name. Shared internal functions live in [`@Titta/private`](@Titta/private). The session field `softwareInfo.tittaVersion` records the release returned by `Titta.getVersion()`.

The Titta class is the main workhorse of this toolbox, providing a wrapper around the Tobii Pro SDK as well as the Titta.SDK.EyeTracker class described below, and a convenient graphical user interface (rendered through PsychToolbox) for participant setup, calibration and validation. Only the `Titta.calibrate()` and [`Titta.calibrateAdvanced()`](#advanced-calibration) participant setup and calibration interfaces require PsychToolbox.

### The `Titta`, `Titta.SDK.EyeTracker` and `TittaPy` classes
[The `Titta` C++ class, the `Titta.SDK.EyeTracker` MATLAB/Octave wrapper and the `TittaPy` Python wrapper](#titta-tittasdkeyetracker-tittapy-classes) are alternatives to the Tobii Pro MATLAB and Python SDKs for handling data streams and calibration, and can be used without making use of the Titta interface. The C++ code can be compiled and used as a static library without Matlab/Octave or Python. It is used by both the MATLAB and Python versions of Titta under the hood (Titta users can access it directly through the [`Titta.buffer` property](#properties)).

Besides providing access to the same tracker functionality as the Tobii Pro MATLAB SDK, it has two main features: (1) more complete and granular access to the data streams: (a): support for both consuming (destructive) and peeking (non-destructive) data streams; (b): support for only accessing or clearing specific parts of the tracker's data streams; and (c) data provided as structs-of-arrays instead of arrays-of-structs which makes data access significantly simpler and is much more memory efficient. The second main feature is (2) asynchronous calibration methods, allowing to issue non-blocking method calls for all stages of the calibration process, such that the interface can remain responsive. It furthermore offers GNU Octave support, which the MATLAB SDK has dropped since version 1.10, and provides eye openness data alongside data in the gaze stream instead of in a separate stream that the user then has to link up later themselves. Finally, other functions implemented in [`Titta.SDK.EyeTracker`](#titta-tittasdkeyetracker-tittapy-classes) provide return values that are a bit friendlier to use in MATLAB/Octave, in the author's opinion (e.g. `double`s which are MATLAB's native data type instead of `single`s) and no use of MATLAB classes to just hold plain data.

On the Python side, besides the above benefits, use of the `Titta` C++ wrapper in [`TittaPy`](#titta-tittasdkeyetracker-tittapy-classes) prevents issues where data is lost with the Tobii Python SDK's callback-style interface if the user does not sleep or yield often enough in their code, and also provides data from the various streams as a dict-of-lists instead of a list-of-dicts, which in the author's opinion is easier to use, and is straightforwardly transformed to a `pandas.DataFrame`, or saved to an HDF5 file.

### The `TalkToProLab` class
[The class definition](@TalkToProLab/TalkToProLab.m) lists the methods. Their implementations are in the same class folder. Use `TalkToProLab.DummyMode()` to run without connecting to Pro Lab.

The `TalkToProLab` class provides an implementation of [Tobii Pro Lab](https://www.tobiipro.com/product-listing/tobii-pro-lab/)'s External Presenter interface, allowing experiments to be created and run from MATLAB/Octave with PsychToolbox or other presentation methods, while recording, project management, recording playback/visualization and analysis can be performed in Tobii Pro Lab.

The `TalkToProLab` class must be able to communicate with the External Presenter interface of Pro Lab for it to operate. As such, to use the `TalkToProLab` class, do the following:
1) Open an External Presenter project in Tobii Pro Lab, make sure its name matches what you provide to the [`TalkToProLab` constructor](#construction-1).
2) Navigate to the 'record'-tab in Pro Lab
3) Make sure that the External presenter button is red and says 'not connected'
4) Run this script

### Titta for Python
The folder [python](/python) contains Titta for [PsychoPy](https://www.psychopy.org/), with the same functionality as the MATLAB version. Start with its [readme](/python/README.md), [demos](/python/demos/README.md) and [analysis scripts](/python/demo_analysis/README.md). Both versions read each other's [HDF5 recordings](HDF5_FORMAT.md).

The settings, events and methods that are documented on this page have the same names in Python, but in snake case. For example, `settings.cal.autoPace` is `settings.cal.auto_pace`, and `EThndl.calibrateAdvanced()` is `tracker.calibrate_advanced()`. These are different:

|MATLAB|Python|
|---|---|
|`EThndl = Titta(settings); EThndl = EThndl.setDummyMode();`|`tracker = Titta(settings, dummy=True)`|
|`calibrate(wpnt,eye,flag,previousCalibs)`|`calibrate(win, eye, flag=flag, previous=previous)`|
|`Titta.saveDataToHDF5(data,filename,true)`|`session.save(filename, append_version=True)`, where `session` comes from `collect_session_data()`|
|`Titta.loadDataFromHDF5()`|`titta.load_session()`|
|`Titta.getTimeAsSystemTime(t)`|`titta.time.to_system_time(t)`|
|`settings.tobiiSDKVersion`|`settings.sdk_version`|
|`settings.UI`|`settings.ui`|
|`settings.UI.button.val.continue`|`settings.ui.button.val.continue_`, as `continue` is a reserved word|
|`settings.UI.hardExitClosesPTB`, `settings.UI.cursor`, `useExtendedNotify`|Not in Python|
|`fun(titta,pointID,posNorm,posPix,stage,event,result)`|`fun(event)`, with one [`PointEvent`](/python/src/titta/calibration/controller.py) that has all of these. Controllers receive it in `receive_update(event)`|
|`{stage,'collect_point',pointID,posNorm}`|`(stage, 'collect_point', point_id, pos_norm)`|
|Pixels from the top left of the window|Pixels of PsychoPy, from the center of the window with y upward, in display functions, events and controllers. Gaze is in pixels from the top left in both|

## Usage
As demonstrated in the [demo scripts](demo_experiments), the toolbox is configured through
the following interface:
1. Retrieve (default) settings for eye tracker of interest: `settings =
Titta.getDefaults('tracker model name');` Supported eye trackers and their corresponding model names in the Tobii Pro SDK/Titta are:

    |Eye tracker|Model name|
    |---|---|
    |Tobii Pro Spectrum|`Tobii Pro Spectrum`|
    |Tobii Pro Fusion|`Tobii Pro Fusion`|
    |Tobii Pro TX300|`Tobii TX300`|
    |Tobii Pro T60 XL|`Tobii T60 XL`|
    |Tobii Pro Spark|`Tobii Pro Spark`|
    |Tobii Pro Nano|`Tobii Pro Nano`|
    |Tobii Pro X3-120|`Tobii Pro X3-120` or `Tobii Pro X3-120 EPU`|
    |Tobii Pro X2-60|`X2-60_Compact`|
    |Tobii Pro X2-30|`X2-30_Compact`|
    |Tobii Pro X60|`Tobii X60`|
    |Tobii Pro X120|`Tobii X120`|
    |Tobii Pro T60|`Tobii T60`|
    |Tobii Pro T120|`Tobii T120`|
    |Tobii 4C<sup>*</sup>|`IS4_Large_Peripheral`|

    Note that the VR eye trackers are not supported by Titta. Note also that although Tobii dropped support for all legacy eye trackers in the latest release of the Tobii Pro SDK, Titta will keep supporting them.

    <sup>*</sup>Note that a Pro upgrade license key is required to be able to use the Tobii 4C for research purposes, and for it to function with Titta. Unfortunately, the Pro upgrade license key is no longer sold by Tobii Pro. If you try to use a 4C without upgrade key with Titta, you will not receive data streams, and some calls, such as `calibrate()`, will yield `error 201: TOBII_RESEARCH_STATUS_SE_INSUFFICIENT_LICENSE`.

2. Change settings from their defaults if wanted (see [supported options](#supported-options) section below)
3. Create a Titta instance using this settings struct: `EThndl = Titta(settings);`
4. Interact with the eye tracker using the below API.
5. When calling `Titta.calibrate()`, a participant setup and calibration and validation interface is shown. For each screen, several keyboard hotkeys are available to activate certain functionality. By default, the hotkey for each button is printed in the button's label. It can be configured to different keys with the `settings.UI.button` options [listed below](#supported-options). In addition, a few global hotkeys are available. These are documented below in the API documentation of the `Titta.calibrate()` method. A more advanced participant setup, calibration and validation interface intended especially to enable work with participants who are unable to follow instructions such as infants and non-human primates is provided by the [`Titta.calibrateAdvanced()`](#advanced-calibration) function. The validation screen of both interfaces lists the data quality of the gaze signal recorded during validation, see below for [a description of the reported data quality metrics](#validation-screen).
6. The [analysis demos](demo_analysis) use recordings from the readme experiments. Place session MAT files in `demo_analysis/data/mat` and stimulus images in `demo_analysis/stimuli`. Edit the options at the top of each script.
   - Run [a_trialDataQuality](demo_analysis/a_trialDataQuality.m) directly on session files to report missing and invalid samples per trial and calibrated eye. [a_showValidation](demo_analysis/a_showValidation.m) exports the selected validation in each session. Set `selectedOnly=false` for all usable episodes or `drawCalibration=true` to include calibration samples.
   - Run [a_ophakker](demo_analysis/a_ophakker.m) and then [b_detFix](demo_analysis/b_detFix.m) with I2MC installed for fixation analyses. [c_showFix](demo_analysis/c_showFix.m) has optional batch export. [c_scanpath](demo_analysis/c_scanpath.m) and [c_gazeVideo](demo_analysis/c_gazeVideo.m) produce individual overlays. Turn off `showFixations` to replay raw gaze without I2MC.
   - [d_heatmap](demo_analysis/d_heatmap.m) uses fixation durations. [d_heatmapVideo](demo_analysis/d_heatmapVideo.m) uses raw gaze by default and can also use fixations. Set the viewing distance and Gaussian width in [heatmapOptions](demo_analysis/function_library/heatmapOptions.m). A positive `gridStep` enables approximate spatial binning for faster video export. Both scripts run independently of [AOI analysis](demo_analysis/AOIs/README.md).

The [anti-saccade demos](demo_experiments/antiSaccade) show practice feedback by default. Change `sv.practiceFeedback` in [antiSaccadeParameters](demo_experiments/antiSaccade/antiSaccadeParameters.m) to disable it or change the response criteria. The feedback scores the first sustained horizontal displacement and is intended for training only.

See the [networked experiment](demo_experiments/LSL/README.md), [showGaze](demo_analysis/LSL/showGaze.m) for synchronized replay and [LSL_latencyTest](tests/LSL_latencyTest.m) for local loopback and remote reception measurements.

### Validation screen
The validation screens of both `Titta.calibrate()` and [`Titta.calibrateAdvanced()`](#advanced-calibration) report several data quality metrics for the gaze data recorded during validation. These metrics are also converted to text by `Titta.getValidationQualityMessage()` and this text is stored as a timestamped message in the Titta message stream (see `Titta.getMessages()`) as part of the validation procedure. This message as well as the calibration data from which it is generated is stored to file by most of the data saving functions in Titta (see details in the documentation of each function, it depends on the format's capabilities). See [this script](demo_analysis/a_validationAccuracy.m) for an example of extracting the data quality metrics of a validation from the `.mat` files stored by `Titta.saveData()`.

For validation, by default, 0.5 s of gaze data is collected per validation point (see [`settings.val.collectDuration`](#supported-options)). [`Titta.validationQuality`](@Titta/validationQuality.m) computes the metrics separately for each recorded eye. RMS excludes pairs separated by more than 1.5 nominal sample intervals.

|Metric|data field|description|
|---|---|---|
|Offset (accuracy)|`acc1D` and `acc2D`|The "accuracy is the closeness of the gaze position reported by the eye-tracking setup to the actual gaze position of the participant" ([Niehorster, Santini et al., 2020](https://doi.org/10.3758/s13428-019-01307-0)), which in Titta is operationalized as the average offset of the recorded gaze positions from the validation target. `acc1D` is the average of the Euclidian distances of each sample from the target, whereas `acc2D` contains the average signed horizontal and vertical offsets from the target (these can be zero when `acc1D` is not, for instance when the gaze samples spread evenly around a validation target).|
|SD (precision)|`STD1D`|"Precision is defined as the closeness of a set of repeated gaze position measurements obtained under identical conditions (i.e., obtained from an eye that has not rotated)" ([Niehorster, Zemblys et al., 2020](https://doi.org/10.3758/s13428-020-01400-9)). STD indicates the spatial spread of a sequence of gaze points (more precisely it is a measure of dispersion around the centroid of a sequence of gaze positions). As per equation 2 in [Niehorster, Zemblys et al. (2020)](https://doi.org/10.3758/s13428-020-01400-9), it is computed as the square-root of the sum of the horizontal and vertical variance of the recorded gaze positions.|
|RMS (precision)|`RMS1D`|RMS in Titta refers to RMS-S2S precision, or "the root mean square of the displacement between successive gaze positions", which loosely speaking gives an indication of how spiky the gaze signal is ([Niehorster, Zemblys et al., 2020](https://doi.org/10.3758/s13428-020-01400-9)).|
|Data loss|`dataLoss`|One minus the number of valid samples divided by the expected count at the nominal sampling frequency. This includes missing and invalid samples. Stored and displayed as a percentage. An empty interval has 100% loss.|

### Calibration displays

By default, calibration and validation points are shown as simple fixation points. To show something else, set `settings.cal.drawFunction` for `Titta.calibrate()`, or `settings.advcal.drawFunction` for `Titta.calibrateAdvanced()`. Titta comes with several displays that you can use as they are in your studies:

|Class|What is shown|Demo|
|---|---|---|
|`Titta.calibration.AnimatedDisplay`|A fixation point that moves from point to point and then shrinks|[`readmeMinimal.m`](/demo_experiments/readmeMinimal.m)|
|`Titta.calibration.ImageDisplay`|Images or animated GIFs|[`readmeImageCal.m`](/demo_experiments/readmeImageCal.m)|
|`Titta.calibration.VideoDisplay`|Videos|[`readmeVideoCal.m`](/demo_experiments/readmeVideoCal.m)|
|`Titta.calibration.MultiTargetDisplay`|All points of a calibration step together, one of which is active|[`readmeAdvancedCalibration_auto.m`](/demo_experiments/readmeAdvancedCalibration_auto.m)|

For example:

```matlab
calViz = Titta.calibration.AnimatedDisplay();
settings.cal.drawFunction = @calViz.doDraw;
```

#### Making your own display

If your participants or research question need a different target, you can write your own display. The [classes above](/%2BTitta/%2Bcalibration) also serve as examples to start from. This class shows a dot that shrinks at each point:

```matlab
classdef ShrinkingDot < handle
    properties
        duration = .5;  % s
        color    = 255;
    end
    properties (Access=private)
        startT;
    end
    methods
        function ready = doDraw(obj,wpnt,drawCmd,pointID,pos,tick,stage)
            if ismember(drawCmd,{'sequenceCleanUp','fullCleanUp'})
                return
            end
            if ismember(drawCmd,{'new','redo'})
                obj.startT = GetSecs();
            end
            progress = min((GetSecs()-obj.startT)/obj.duration,1);
            radius   = 30-25*progress;
            Screen('gluDisk',wpnt,obj.color,pos(1),pos(2),radius);
            ready    = progress==1;     % collect data once the dot is small
        end
    end
end
```

Save it as `ShrinkingDot.m` on the MATLAB path, and use it in the same way as the displays that come with Titta:

```matlab
calViz = ShrinkingDot();
settings.cal.drawFunction = @calViz.doDraw;
```

Titta calls the function for each frame in which a point is shown, after filling the window with the background color. The function only draws, Titta flips the window. Its inputs are:

|Input|Contents|
|---|---|
|`wpnt`|Window pointer of the participant screen|
|`drawCmd`|<ul><li>`new`: first frame of a point</li><li>`draw`: the frames after that</li><li>`redo`: the operator wants to start over with this point</li><li>`sequenceCleanUp`: the next point does not follow on from the last one, so do not move there from it</li><li>`fullCleanUp`: calibration or validation ended or was stopped. Release what is no longer needed, such as textures. This can be sent more than once, and more points can follow later</li></ul>|
|`pointID`|Row of the point in `pointPos` in the settings|
|`pos`|Position `[x y]` of the point in pixels, from the top left of the window|
|`tick`|Frame counter|
|`stage`|`cal` or `val`|

For the two cleanup commands, the last four inputs are `nan` and no output is requested. Otherwise, return `true` if collecting data for the point may start, and `false` if the participant cannot fixate it yet, for example because it is still moving.

### Advanced calibration

The two supplied controllers support offline replay. Instantiate a controller with an empty tracker and reward provider, configure the same points and resolution, then call `[commands,on] = controller.advance(frame)`. The returned values are the requested Titta commands and reward state. Live experiments continue to use `tick()`.

- `frame.gaze` holds the same window of samples as `buffer.peekN('gaze',...)`. `frame.time` is the current system timestamp in microseconds. `frame.keys` is a cell array of pressed key names.
- Pass controller events through `receiveUpdate` in order, or use `frame.update` for one cell array of callback arguments before a decision.
- For primate training supply `frame.random` in [0,1] and for randomized validation supply `frame.order` with the target permutation. These are generated by the live adapter.
- `Titta.calibration.MultiStepController.calAfterEachStep` selects whether to compute after each step or only after collecting the last step. See [the replay tests](tests/matlabRegression.m).

Titta's default calibration/validation routine `Titta.calibrate()` performs a calibration and validation flow in a fully automated fashion based on the number and positions of calibration and validation targets configured by the user. While this routine generally works well with healthy human adult participants, the lack of adaptability in the calibration procedure makes achieving calibration much more difficult in participants that are unable or unwilling to follow verbal instructions, such as infants, children with autism spectrum disorder, and nonhuman animals. We have therefore additionally provided `Titta.calibrateAdvanced()`, a flexible and adaptive interface for calibrating and validating eye trackers. `Titta.calibrateAdvanced()` presents a control panel that provides the experimenter with full control over when to show and collect gaze data for specific calibration points, whether and when to re-collect gaze data for calibration points, and which of the collected calibration points to use to compute the calibration. This functionality is shown in the [`demo_experiments/readmeAdvancedCalibration.m`](/demo_experiments/readmeAdvancedCalibration.m) script.

Instead of the user manually performing the calibration or validation, such as indicating when and for which calibration or validation points to (re-)collect data, the operation of the `Titta.calibrateAdvanced()` interface can also be controlled by an automated calibration controller class. Such a class interoperates with a programming interface in `Titta.calibrateAdvanced()` that has been developed to enable automated operation of the interface. A calibration controller class receives information from `Titta.calibrateAdvanced()` about the current state of the interface and can perform functions such as, for instance, monitoring the gaze data provided by the eye tracker in real time and launching the collection of calibration data once the gaze is close enough to a given location on the screen, and then performing calibration once enough data has been collected. This functionality is shown in the [`demo_experiments/readmeAdvancedCalibration_auto.m`](/demo_experiments/readmeAdvancedCalibration_auto.m) script.

Finally, an automated calibration controller class has been developed that uses `Titta.calibrateAdvanced()`'s automated operation programming interface to provide an automated calibration and validation procedure for participants who are unable to follow instructions, which was specifically designed for nonhuman primates. This functionality is shown in the [`demo_experiments/readmeAdvancedCalibration_nonhuman_primate.m`](/demo_experiments/readmeAdvancedCalibration_nonhuman_primate.m) script.

#### Controller events and commands

`Titta.calibrateAdvanced()` reports to a controller by calling `settings.advcal.cal.pointNotifyFunction` and `settings.advcal.val.pointNotifyFunction`. When `useExtendedNotify` is true, the calls are `fun(titta, pointID, posNorm, posPix, stage, event, result)`. `posNorm` is the point's position in normalized tracker coordinates and `posPix` its position on the screen in pixels. For events that do not concern a specific point, `pointID`, `posNorm` and `posPix` are empty. `stage` is `cal` or `val`: the mode the interface is in when the event is sent. When `useExtendedNotify` is false, only completed points are reported and no event name is passed: `fun(titta, pointID, posNorm, posPix, 'cal', result)` and `fun(titta, pointID, posNorm, posPix, 'val')`.

|Event|Sent to the function for|When|`result`|
|---|---|---|---|
|`cal_enter`|`val`|Interface switched from validation to calibration mode|`[]`|
|`val_enter`|`cal`|Interface switched from calibration to validation mode|`[]`|
|`cal_activate`, `val_activate`|current mode|Controller switched on|`[]`|
|`cal_deactivate`, `val_deactivate`|the mode in the event's name|Controller switched off, also when the new mode has no controller|`[]`|
|`cal_collect_started`, `val_collect_started`|current mode|Point is about to be shown|`[]`|
|`cal_collect_cancelled`, `val_collect_cancelled`|current mode|Stopped showing a point before its data was collected. Not followed by `cal_collect_done` or `val_collect_done`|`[]`|
|`cal_collect_done`|`cal`|Collection for a point ended|SDK result, success if `result.status==0`|
|`val_collect_done`|`val`|Collection for a point ended|The validation record|
|`cal_discard`|`cal`|Data for a point was discarded|SDK result, success if `result.status==0`|
|`val_discard`|`val`|Data for a point was discarded|`[]`|
|`cal_compute_and_apply`|`cal`|Computation of a calibration ended|SDK result. Successful if `result.status==0` and `result.calibrationResult.status` starts with `Success`|
|`cal_load`|`cal`|A stored calibration was loaded, also when the previous one is restored after a failed load|SDK result|
|`cal_cleared`|`cal`|Calibration was cleared, also because of a change of eye or because loading a calibration failed|`[]`|
|`cal_finished`, `val_finished`|current mode|Interface is closing|Output of `calibrateAdvanced()`|

A controller's `tick()` returns a cell array of commands. Commands for a mode other than the current one are ignored. A command that is not possible yet because the interface is busy, for example clearing while the eye tracker computes a calibration, is carried out as soon as it is possible. It is dropped if the operator starts a new calibration, loads a snapshot, changes mode or switches the controller off before that.

|Command|Action|
|---|---|
|`{stage,'collect_point',pointID,posNorm}`|Show the point and collect data for it. Ignored if the point is already queued, shown or collecting|
|`{stage,'discard_point',pointID,posNorm}`|Cancel the point if it is queued or shown, and discard any data it already has. Always answered with a `cal_discard` or `val_discard` event|
|`{'cal','compute_and_apply'}`|Compute and apply a calibration. If nothing changed since the last computation, that result is reported again|
|`{'cal','clear'}`|Clear the calibration|
|`{stage,'disable_controller'}`|Switch the controller off|

#### Calibration indices

In the output of `Titta.calibrateAdvanced()`, `selectedCal` is `[attempt cal]`: `attempt{selectedCal(1)}.cal{selectedCal(2)}` holds the calibration that is in use. A `cal` of 0 means that the attempt has no successful calibration, so the tracker's default calibration is in use. `[nan nan]` means that nothing was selected. `whichCal` of a validation record uses the same numbering. For `Titta.calibrate()`, `selectedCal` is the index of the attempt, or `nan` if nothing was selected.

A detailed description of the functionality of `Titta.calibrateAdvanced()` and the automated calibration procedure is provided in [Niehorster et al. (2024)](https://doi.org/10.3758/s13428-024-02540-y). When using this functionality, please cite this paper. A video demoing the advanced calibration interface and the automated calibration flow for nonhuman primates is available here: [https://www.youtube.com/watch?v=THui9tIrM2s](https://www.youtube.com/watch?v=THui9tIrM2s).

## API
### `Titta` class
Help on each of the below listed static methods, methods and properties can be had inside MATLAB by typing on the commands line `help Titta.<function name>`, e.g. `help Titta.calibrate`. Help on the constructor is had with `help Titta.Titta`.
#### Static methods
The below method can be called on a Titta instance or on the Titta class directly.

|Call|Inputs|Outputs|Description|
| --- | --- | --- | --- |
|`getDefaults()`|<ol><li>`tracker`: a supported eye tracker model name or one discovery result. The latter also sets the serial number and SDK major version.</li></ol>|<ol><li>`settings`: struct with all supported settings for a specific model of eyeTracker</li></ol>|Gets all supported settings with defaulted values for the indicated eyeTracker, can be modified and used for constructing an instance of Titta. See the [supported options](#supported-options) section below.|
|`getFileName()`|<ol><li>`filename`: filename (including path) where mat file will be stored</li><li>`doAppendVersion`: optional. Boolean indicating whether version numbers (`_1`, `_2`, etc) will automatically get appended to the filename if the destination file already exists. Default: `false`.</li><li>`ext`: optional. Extension to use when checking if file exists. Default: 'mat'.</li><li>`ignoreSuffix`: optional. Ignore suffixes when checking if files with the provided filename exist. E.g. if `test` is provided as filename, and `test_gaze.tsv` exists at the provided path, this will be considered a hit when the `_gaze` suffix is ignored. Default: `false`.</li><li>`addExt`: optional. Add the extension `ext` to the end of the output filename. May be unwanted when generating a base filename, such as when storing data to a series of TSV files. Default: `true`.</li></ol>|<ol><li>`filename`: filename with versioning added where data file could be saved.</li></ol>|Get filename for saving data, with optional versioning.|
|`getTimeAsSystemTime()`|Optional Psychtoolbox timestamp in seconds.|Tobii system time in microseconds (int64).|Without an argument, uses `GetSecs` when available and otherwise reads the SDK clock (on macOS always the SDK clock). The clock choice is cached on first use. On Windows, explicit timestamps are converted from seconds to microseconds. On Linux, conversion also uses Psychtoolbox's `GetSecs('AllClocks')` to map between clocks. On macOS, the offset between `GetSecs` and the SDK clock is measured at each conversion. As this offset changes over time and when the computer sleeps, convert timestamps soon after the event.|
|`getCalValPoints()`|`'calibration'` or `'validation'`, optional count, horizontal and vertical margins|`N`-by-2 normalized target positions|Defaults to five calibration points with 10% margins or four validation points with 20% margins. One margin applies to both axes. Use a margin of 0 to put targets on the edge.|
|`getEyesToUse()`|Tracker or session data, optional system timestamps in microseconds|Logical `[left right]` or a 2-by-N mask|Select eyes for gaze processing at the requested times.|
|`getValidationSummary()`|Calibration output or `data.calibration`|Table in MATLAB, struct array in Octave|One row per eye per completed validation. `Selected` marks the final usable validation for the selected calibration in each session. Angles are in degrees and `DataLoss` is a percentage.|
|`getValidationQualityMessage()`|<ol><li>`cal`: a list of calibration attempts, a specific calibration attempt, or a specific validation data quality struct</li><li>`kCal`: an (optional) index into the list of calibration attempts to indicate which to process</li></ol>|<ol><li>`message`: A tab-separated text rendering of the per-point and average validation data quality for each eye that was calibrated</li></ol>|Provides a textual rendering of data quality as assessed through a validation procedure.|
|`saveData()`|<ol><li>`data`: data (struct) to be saved to a `.mat` file. Data would usually be what is returned by `Titta.collectSessionData()` but can be anything, and can optionally include extra metadata added by the user.</li><li>`filename`: filename (including path) where mat file will be stored</li><li>`doAppendVersion`: optional. Boolean indicating whether version numbers (`_1`, `_2`, etc) will automatically get appended to the filename if the destination file already exists. Default: `false`.</li><li>`useV73`: optional. Set to `true` to force MAT v7.3. The default uses the configured MAT format and falls back to v7.3 if a variable is too large.</li></ol>|<ol><li>`filename`: filename at which the data was saved.</li></ol>|Save data returned by `Titta.collectSessionData()` directly to mat file at the specified location.|
|`saveDataToHDF5()`|Session data, filename, optional `doAppendVersion` (default false) and gzip level (0–9, default 1)|Final filename|Save a self-contained [HDF5 recording](HDF5_FORMAT.md) with snake_case paths, detailed calibration, validation summary and experiment fields. SDK gaze measurements use single precision.|
|`loadDataFromHDF5()`|Filename and optional path or cell array of paths|Session struct|Reconstruct MATLAB field names and types. Use e.g. `{'data/gaze','messages','validation_summary'}` to skip images and detailed calibration.|
|`saveGazeDataToTSV()`|<ol><li>`data`: data (struct) from which gaze and messages are to be saved to `.tsv` files. `data` is expected to contain the fields from `Titta.CollectSessionData()`, and as such messages are expected at `data.messages`, and gaze data at `data.data.gaze`. Tab characters in the messages are replaced with `\t`.</li><li>`filenameBase`: filename (including path) where the files will be stored.</li><li>`doAppendVersion`: optional. Boolean indicating whether version numbers (`_1`, `_2`, etc) will automatically get appended to the filenameBase if the destination files already exist. Default: `false`.</li><li>`messageTruncateMode`: optional. Specify what happens with messages that consist of more than one line. By default (mode: `truncate`) only the first line of such messages is stored. Mode `replace` replaces newline characters with `\n`.</li></ol>|<ol><li>`filenameBase`: filename base at which the files were saved.</li></ol>|Save gaze data and messages returned by `Titta.collectSessionData()` to tsv files at the specified location.|

#### Construction
An instance of Titta is constructed by calling `Titta()` with either the name of a specific supported eye tracker model (in which case default settings for this model will be used) or with a settings struct retrieved from `Titta.getDefaults()`, possibly with changed settings (passing the settings struct unchanged is equivalent to using the eye tracker model name as input argument).

#### Methods
The following method calls are available on a Titta instance:

|Call|Inputs|Outputs|Description|
| --- | --- | --- | --- |
|`waitFor()`|`'gaze'` or `'eyeImage'`, optional timeout in seconds (default 5), optional `requireValid` (default false, gaze only)|`[success,sample]`|Waits for a new sample without consuming it. Start recording first. With `requireValid=true`, at least one calibrated eye must have a valid gaze point. Standalone eye openness can satisfy a gaze wait only when validity is optional. A timeout returns `false` and `[]`, or raises an error when called without outputs.|
|`setDummyMode()`||<ol><li>`obj`: `Titta.DummyMode` instance (output cannot be ignored)</li></ol>|Turn the current `Titta` instance into a dummy mode class. Mouse events are buffered and sampled at the configured gaze rate. This uses a Psychtoolbox event queue (`KbQueueCreate`) for the mouse while gaze is recorded. There can be only one queue per device, so starting gaze raises an error if your code already has a queue for the mouse. Do not create one while gaze is recorded, as that silently replaces the queue of the dummy mode. Hold the left or right button to invalidate the corresponding eye, or the middle button for both. Before starting gaze, set `buffer.missingIntervals` to rows of start and end times in milliseconds since recording start to simulate gaps (end excluded). Set `buffer.replayGaze` to saved `data.gaze` to replay all recorded gaze fields instead of using the mouse. System timestamps are rebased to the new recording start. Original sample intervals and device timestamps are preserved. See [demoDummyGazeReplay](demo_experiments/demoDummyGazeReplay.m).|
|`getOptions()`||<ol><li>`settings`: struct with current settings</li></ol>|Get active settings, returns only those that can be changed in the current state (which is a subset of all settings once `init()` has been called)|
|`setOptions()`|<ol><li>`settings`: struct with updated settings</li></ol>||Change active settings. First use `getOptions()` to get an up-to-date settings struct, then edit the wanted settings and use this function to set them|
|`init()`|<ol><li>`address`: optional. A specific eye tracker address or a single discovery result</li></ol>||Connect to the Tobii eye tracker and initialize it according to the requested settings. A supplied address uses the configured SDK. A discovery result selects its own SDK and address for this connection. Both bypass discovery.|
|`calibrate()`|<ol><li>`wpnt`: window pointer to PsychToolbox screen where the calibration stimulus should be shown. See `PsychImaging('OpenWindow')` or `Screen('OpenWindow')`. Can be an array of two window pointers. In this case, the first window pointer is taken to refer to the participant screen, and the second to an operator screen. In this case, a minimal interface is presented on the participant screen, while full information is shown on the operator screen, including a live view of gaze data and eye images (if available) during calibration and validation.</li><li>`eye`: optional, `'both'` (default), `'left'` or `'right'`. With previous calibrations, `[]` uses the selected attempt's eye.</li><li>`flag`: optional. Flag indicating whether this call to calibrate should cause the eye-tracker to enter before start calibration, or exit calibration mode when finished. The flag is a bitfield whose values can be bitand()ed together. Understood values: `1`: enter calibration mode when starting calibration; `2`: exit calibration mode when calibration finished. Default: `3`: both enter and exit calibration mode during this function call. Used for bimonocular calibrations, when the `calibrate()` function is called twice in a row, first to calibrate the first eye (use `flag=1` to enter calibration mode here but not exit), and then a second time to calibrate the other eye (use `flag=2` to exit calibration mode when done).</li><li>`previousCalibs`: `calibrationAttempt` struct returned by a previous run of `Titta.calibrate()`. Allows to prepopulate the interface with previous calibration(s). The previously selected calibration is made active and it can then be revalidated and used, or replaced. Note that the `previousCalibs` functionality should be used together with bimonocular calibration _only_ when the calibration of the first eye is not replaced (validating it is ok, and recommended). This because prepopulating calibrations for the second eye will load this previous calibration, and thus undo any new calibration for the first eye.</li></ol>|<ol><li>`calibrationAttempt`: struct containing information about the calibration/validation run</li></ol>|Do participant setup, calibration and validation. Issue `help Titta.calibrate` on the matlab command prompt for further documentation.|
|`calibrateAdvanced()`|<ol><li>`wpnt`: an array of two window pointers to PsychToolbox screens where the calibration stimulus and operator interfaces should be shown. See `PsychImaging('OpenWindow')` or `Screen('OpenWindow')`. The first window pointer is taken to refer to the participant screen, and the second to an operator screen.</li><li>`eye`: optional, `'both'` (default), `'left'` or `'right'`. With previous calibrations, `[]` uses the selected attempt's eye.</li><li>`previousCalibs`: `calibration` struct returned by a previous run of `Titta.calibrateAdvanced()`. Allows to prepopulate the interface with previous calibration(s). The previously selected calibration is made active and it can then be revalidated and used, or replaced.</li><li>`controller`: optional calibration controller.</li></ol>|<ol><li>`calibration`: struct containing information about the calibration/validation run</li></ol>|Do participant setup, calibration and validation using an [advanced procedure suitable participants who are unable to follow instructions](#advanced-calibration). Issue `help Titta.calibrateAdvanced` on the matlab command prompt for further documentation.|
|`sendMessage()`|<ol><li>`message`: Message to store in the session</li><li>`time`: (optional) timestamp of the message (in seconds, will be stored as microseconds). Candidate times are the timestamps provided by PsychToolbox, such as the timestamp returned by `Screen('Flip')` or keyboard functions such as `KbEventGet`.</li></ol>|<ol><li>`time`: timestamp (microseconds) stored with the message</li></ol>|Uses the current SDK timestamp when no time is supplied.|
|`getMessages()`||<ol><li>`messages`: returns Nx2 cell array containing N timestamps (microseconds, first column) and the associated N messages (second column)</li></ol>|Get all the timestamped messages stored during the current session.|
|`collectSessionData()`||<ol><li>`data`: struct with all information and data collected during the current session. Contains information about all calibration attemps; all timestamped messages; eye-tracker system information; setup geometry and settings that are in effect; and log messages generated by the eye tracker; and any data in the buffers of any of the eye-tracker's data streams</li></ol>|Includes `data.softwareInfo` with the platform, MATLAB or Octave and Psychtoolbox versions, the Titta, SDK and LSL MATLAB release numbers, and the active SDK MEX filename and build version (`unknown` for older binaries).|
|`deInit()`||<ol><li>`log`: struct of log messages generated by the eye tracker during the current session, if any.</li></ol>|Close connection to the eye tracker and clean up|


#### Selecting eyes for calibration and gaze

Pass the eye directly to `calibrate(wpnt,eye,flag,previousCalibs)` or `calibrateAdvanced(wpnt,eye,previousCalibs,controller)`. When migrating older scripts, remove `settings.calibrateEye` and insert the eye argument after the window pointer. A single `EThndl.calibrate(wpnt)` still requests both eyes. For sequential monocular calibration, keep the same SDK calibration session open for both calls.

```matlab
first = EThndl.calibrate(wpnt,'left',1);
if ~first.wasSkipped
    second = EThndl.calibrate(wpnt,'right',2);
end
```

Successful entry into calibration mode clears Titta's known calibration, including on a zero-point run. Skipping before entry preserves it. A successful computation sets the mask reported by the SDK, which may include both eyes after the second monocular call. Loading a snapshot restores its mask. Each result in `calibrateHistory` records the final `calibratedEyes`, a `systemTimeStamp` and a timestamped `eyeHistory`.

Use `Titta.getEyesToUse(EThndl)` for a live mask or `Titta.getEyesToUse(dat,dat.data.gaze.systemTimeStamp)` for sample-specific masks. `Titta.gazePixels(gaze,resolution,dat)` combines this selection with sample validity. Both eyes are eligible when neither is known to be calibrated, including dummy mode. Applications requiring a confirmed calibration can check `any(EThndl.calibratedEyes)`. For older files, Titta uses the selected SDK result or saved eye setting when available. Without timestamped history it cannot reconstruct changes within a recording.

#### Properties
The following **read-only** properties are available for a Titta instance:

|Property|Description|
| --- | --- |
|`geom`|Filled by `init()`. Struct with information about the setup geometry known to the eye tracker, such as screen width and height, and the screen's location in the eye tracker's user coordinate system.|
|`calibrationEye`|Requested eye in the calibration interface. The operator can change it from the eye menu.|
|`calibratedEyes`|Logical `[left right]` indicating the calibration known to be applied. Both flags start false.|
|`calibrateHistory`|Returns cell array with information about all calibration attempts during the current session|
|`buffer`|Initialized by call to `init()`. Returns handle to [`Titta.SDK.EyeTracker`](#titta-tittasdkeyetracker-tittapy-classes) instance for interaction with the eye tracker's data streams. This handle can furthermore be used for directly interacting with the eye tracker through the Tobii Pro SDK, but note that this is at your own risk. Titta should have minimal assumptions about eye-tracker state, but I cannot guarantee that direct interaction with the eye tracker does not interfere with later use of Titta in the same session.|
|`deviceName`|Get connected eye tracker's device name.|
|`serialNumber`|Get connected eye tracker's serial number.|
|`model`|Get connected eye tracker's model name.|
|`firmwareVersion`|Get connected eye tracker's firmware version.|
|`runtimeVersion`|Get connected eye tracker's runtime version.|
|`address`|Get connected eye tracker's address.|
|`capabilities`|Get connected eye tracker's exposed capabilities.|
|`supportedFrequencies`|Get connected eye tracker's supported sampling frequencies.|
|`supportedModes`|Get connected eye tracker's supported tracking modes.|
|`systemInfo`|Filled by `init()`. Struct with information about the eye tracker connected to: the device name, serial number, model name, firmware version, runtime version, address, sampling frequency, tracking mode, capabilities, supported sampling frequencies, and supported tracking modes of the connected eye tracker.|

The following **settable** properties are available for a Titta instance:

|Property|Description|
| --- | --- |
|`frequency`|Get or set connected eye tracker's sampling frequency.|
|`trackingMode`|Get or set connected eye tracker's tracking mode.|

#### Supported options
Which of the below options are available depends on the eye tracker model. The `getDefaults()` and `getOptions()` method calls return the appropriate set of options for the indicated eye tracker.

| Option name | Explanation |
| --- | --- |
|`settings.trackingMode`|Some trackers, like the Spectrum with firmware version>=1.7.6, have multiple tracking modes, select tracking mode by providing its name.|
|`settings.freq`|Sampling frequency|
|`settings.serialNumber`|Specify a serial number to require an exact match. Prefix it with `*` (for example, `*ABC123`) to accept any single tracker of the requested model and use the serial number only when several match.|
|`settings.includeEyeOpennessInGaze`|Start and stop eye openness together with gaze by default when supported (except Fusion at 250 Hz). Both calibration interfaces temporarily enable this setting when supported.|
|`settings.licenseFile`|If you tracker needs a license file applied (e.g. Tobii 4C), provide the full path to the license file here, or a cell array of full paths if there are multiple licenses to apply.|
|`settings.tobiiSDKVersion`|Requested SDK major version. The tracker model determines the default. The actual SDK version is recorded in `systemInfo.SDKVersion`.|
|`settings.numTries`|Total discovery attempts per SDK (default 4, capped at 2 for SDK v2). An explicit address bypasses discovery.|
|`settings.allowSDKFallback`|Try v1 if v2 discovery fails and v1 is available (default true). A warning is issued only when fallback succeeds.|
|`settings.calibrationTimeout`|Seconds to wait for a calibration result (default 30). A timeout cannot interrupt a blocking Tobii SDK call. Cleanup may still wait for that call to return.|
|`settings.connectRetryWait`|Delays in seconds between discovery attempts. The last delay repeats if needed. Connection itself is attempted once.|
|`settings.debugMode`|Only for Titta developer use. Prints some debug output to command window.|
|  |  |
|`settings.cal.pointPos`|Nx2 matrix of screen positions (`[0,1]` range) of calibration points, leave empty to do a zero-point calibration, i.e., use the tracker's default calibration.|
|`settings.cal.pointPosTrackerSpace`|Nx2 matrix of screen positions (`[0,1]` range) of calibration points to be sent to the Tobii SDK during calibration. Use when the screen shown to the participant does not match the plane to which the eye tracker is calibrated (e.g. because it is flipped because it is viewed through a mirror). Should be the same size as `settings.cal.pointPos`. See also `settings.val.pointPosTrackerSpace`.|
|`settings.cal.autoPace`|0: manually confirm each calibration point. 1: only manually confirm the first point, the rest will be autoaccepted. 2: all calibration points will be auto-accepted. Applies also to validation points since calibration and validation points are shown as one continuous stream.|
|`settings.cal.paceDuration`|Minimum duration (s) that each calibration point is shown.|
|`settings.cal.doRandomPointOrder`|If true, the calibration points are shown in random order. If false, each row in `settings.cal.pointPos` is worked through in order.|
|`settings.cal.bgColor`|RGB (0-255) background color for calibration/validation screen.|
|`settings.cal.fixBackSize`|Size (pixels) of large circle in fixation cross.|
|`settings.cal.fixFrontSize`|Size (pixels) of small circle in fixation cross.|
|`settings.cal.fixBackColor`|Color (RGB, 0-255) of large circle in fixation cross.|
|`settings.cal.fixFrontColor`|Color (RGB, 0-255) of small circle in fixation cross.|
|`settings.cal.drawFunction`|Function that draws the calibration and validation points on the participant screen, for example `@calViz.doDraw`. If empty, simple fixation points are shown. See [Calibration displays](#calibration-displays).|
|`settings.cal.doRecordEyeImages`|If true, eye images are recorded during calibration and validation, if supported by the eye tracker.|
|`settings.cal.doRecordExtSignal`|If true, external signals are recorded during calibration and validation, if supported by the eye tracker.|
|`settings.cal.pointNotifyFunction`|If provided, this callback is called for each calibration point when collecting data for the point completes (either successfully or failed). Called as `fun(titta, pointID, posNorm, posPix, 'cal', result)`, where `pointID` is the row of the point in `settings.cal.pointPos`.|
|  |  |
|`settings.val.pointPos`|Nx2 matrix of screen positions ([0,1] range) of validation points.|
|`settings.val.pointPosTrackerSpace`|Nx2 matrix of screen positions ([0,1] range) of validation points in tracker space. Only needed when `settings.cal.pointPosTrackerSpace` is specified.|
|`settings.val.paceDuration`|Minimum duration (s) that each validation point is shown.|
|`settings.val.collectDuration`|Amount of validation data (seconds) to collect for each validation point.|
|`settings.val.doRandomPointOrder`|If true, the calibration points are shown in random order. If false, each row in `settings.val.pointPos` is worked through in order.|
|`settings.val.pointNotifyFunction`|If provided, this callback is called for each validation point when collecting gaze data for the point completes. Called as `fun(titta, pointID, posNorm, posPix, 'val')`, where `pointID` is the row of the point in `settings.val.pointPos`.|
|  |  |
|`settings.UI.startScreen`|0: skip head positioning, go straight to calibration; 1: start with head positioning interface.|
|`settings.UI.hardExitClosesPTB`|If `true` (default), pressing shift-escape in the calibration interface causes the PTB window to close.|
|`settings.UI.setup.showEyes`|Show eyes on disk representing head used for head position visualization?|
|`settings.UI.setup.showPupils`|Show pupils in the eyes?|
|`settings.UI.setup.referencePos`|Location of head in trackbox for which head circle exactly overlaps reference circle in the head positioning visualization. [x y z] in cm. If empty, default: middle of trackbox|
|`settings.UI.setup.doCenterRefPos`|if true, reference circle is always at center of screen, regardless of x- and y-components of `settings.UI.setup.referencePos`. If false, circle is positioned `settings.UI.setup.referencePos(1)` cm horizontally and `settings.UI.setup.referencePos(2)` cm vertically from the center of the screen (assuming screen dimensions were correctly set in Tobii Eye Tracker Manager).|
|`settings.UI.setup.bgColor`|RGB (0-255) background color for setup screen.|
|`settings.UI.setup.refCircleClr`|Color of reference circle for head position visualization.|
|`settings.UI.setup.headCircleEdgeClr`|Color of egde of disk representing head used for head position visualization.|
|`settings.UI.setup.headCircleFillClr`|Color of fill of disk representing head used for head position visualization.|
|`settings.UI.setup.eyeClr`|Color of eyes in head.|
|`settings.UI.setup.pupilClr`|Color of pupils in eyes.|
|`settings.UI.setup.crossClr`|Color of cross taking position of ignored eye when doing monocular calibration.|
|`settings.UI.setup.fixBackSize`|Size (pixels) of large circle in fixation cross.|
|`settings.UI.setup.fixFrontSize`|Size (pixels) of small circle in fixation cross.|
|`settings.UI.setup.fixBackColor`|Color (RGB, 0-255) of large circle in fixation cross.|
|`settings.UI.setup.fixFrontColor`|Color (RGB, 0-255) of small circle in fixation cross.|
|`settings.UI.setup.showHeadToSubject`|If `true` (default), the reference circle and head display are shown on the participant monitor when showing setup display.|
|`settings.UI.setup.showInstructionToSubject`|If `true` (default), the instruction text is shown on the participant monitor when showing setup display.|
|`settings.UI.setup.showFixPointsToSubject`|If `true` (default), the fixation points in the corners of the screen are shown on the participant monitor when showing setup display.|
|`settings.UI.setup.instruct.strFun`|Function handle to function producing positioning instruction string. This function should take six inputs: current head position `x`, `y`, and `z` as well as reference position `x`, `y` and `z`.|
|`settings.UI.setup.instruct.font`|See [Text options](#text-options).|
|`settings.UI.setup.instruct.size`|See [Text options](#text-options).|
|`settings.UI.setup.instruct.color`|See [Text options](#text-options).|
|`settings.UI.setup.instruct.style`|See [Text options](#text-options).|
|`settings.UI.setup.instruct.vSpacing`|See [Text options](#text-options).|
|||
|`settings.UI.button.margins`|For all interface buttons, internal margins around their text content.|
|`settings.UI.button.setup.text.font`|Setting for all buttons on the setup screen. See [Text options](#text-options).|
|`settings.UI.button.setup.text.size`|Setting for all buttons on the setup screen. See [Text options](#text-options).|
|`settings.UI.button.setup.text.style`|Setting for all buttons on the setup screen. See [Text options](#text-options).|
|`settings.UI.button.setup.eyeIm`|Toggle button for showing or hiding eye image (if eye tracker provides them). See [Button options](#button-options). Default hotkey: `e`.|
|`settings.UI.button.setup.cal`|Button for starting a calibration. See [Button options](#button-options). Default hotkey: `spacebar`.|
|`settings.UI.button.setup.prevcal`|Button for going to the validation result screen, only available if there are previous successful calibrations. See [Button options](#button-options). Default hotkey: `p`.|
|`settings.UI.button.val.text.font`|Setting for all buttons on the validation result screen. See [Text options](#text-options).|
|`settings.UI.button.val.text.size`|Setting for all buttons on the validation result screen. See [Text options](#text-options).|
|`settings.UI.button.val.text.style`|Setting for all buttons on the validation result screen. See [Text options](#text-options).|
|`settings.UI.button.val.recal`|Button for starting a new calibration. See [Button options](#button-options). Default hotkey: `escape`.|
|`settings.UI.button.val.reval`|Button for revalidating the currently selected calibration. See [Button options](#button-options). Default hotkey: `v`.|
|`settings.UI.button.val.continue`|Button for confirming selection of calibration and returning from the calibration interface to user code. See [Button options](#button-options). Default hotkey: `spacebar`.|
|`settings.UI.button.val.selcal`|Toggle button to bring up or close a calibration selection menu. Only available if there multiple successful calibration are available. See [Button options](#button-options). Default hotkey: `c`.|
|`settings.UI.button.val.setup`|Button for returning to the setup screen. See [Button options](#button-options). Default hotkey: `s`.|
|`settings.UI.button.val.toggGaze`|Toggle button switching on/off an online visualization of current gaze location. See [Button options](#button-options). Default hotkey: `g`. When in dual screen mode, by default the online gaze visualization is only shown on the operator screen. To also show it on the participant screen, hold down the `shift` key while pressing this hotkey.|
|`settings.UI.button.val.toggCal`|Toggle button for switching between showing the validation output and the calibration output on the validation result screen. See [Button options](#button-options). Default hotkey: `t`.|
|`settings.UI.button.val.toggSpace`|Toggle button for switching between showing the validation output and the calibration output on the validation result screen in screen space or in tracker space. Only available if a different tracker space was set up using the settings.cal.pointPosTrackSpace option. See [Button options](#button-options). Default hotkey: `x`.|
|`settings.UI.button.val.toggPlot`|Toggle button for switching between showing the validation result screen and a screen showing timeseries plots of the data collected during validation. See [Button options](#button-options). Default hotkey: `p`.|
|||
|`settings.UI.plot.bgColor`|RGB (0-255) background color for calibration/validation screen.|
|`settings.UI.plot.eyeColors`|Colors to use for plotting the collected validation data for the left and right eye on the validation result screen. Provide as a two-element cell array, `{leftEyeColor,rightEyeColor}`, where each color is RGB (0-255).|
|`settings.UI.plot.lineWidth`|Linewidth (pixels) used for plotting the data.|
|`settings.UI.plot.scrMargins`|Fraction of screen used as blank margin (`[left right top bottom]`) around the plot screen.|
|`settings.UI.plot.panelPad`|Vertical padding between the plot panels, expressed as fraction of screen.|
|`settings.UI.plot.dotPosLine.color`|RGB (0-255) color of lines showing fixation point position on the time series plots.|
|`settings.UI.plot.dotPosLine.width`|Linewidth (pixels) of lines showing fixation point position on the time series plots.|
|`settings.UI.plot.ax.bgColor`|RGB (0-255) background color for plot panels.|
|`settings.UI.plot.ax.lineColor`|RGB (0-255) background color for plot panel axis lines.|
|`settings.UI.plot.ax.lineWidth`|Linewidth (pixels) of plot panel axis lines.|
|`settings.UI.plot.ax.tickLength`|Length of plot ticks, expressed as fraction of screen.|
|`settings.UI.plot.ax.highlightColor`|RGB (0-255) or RGBA (including opacity) color for highlight on plot with context indicating which data recorded during validation was used for data quality calculations.|
|`settings.UI.plot.ax.axisLbls.x`|X-axis label.|
|`settings.UI.plot.ax.axisLbls.offset`|Y-axis labels for plots without context.|
|`settings.UI.plot.ax.axisLbl`|Text formatting options for axis labels, see [Text options](#text-options).|
|`settings.UI.plot.ax.tickLbl`|Text formatting options for tick label values, see [Text options](#text-options).|
|`settings.UI.plot.ax.valLbl`|Text formatting options for validation instance labels atop the plots, see [Text options](#text-options).|
|`settings.UI.plot.but.exit`|Button to exit the plot view and return to the validation result screen. See [Button options](#button-options). Default hotkey: `escape`.|
|`settings.UI.plot.but.valSel`|Toggle button for switching between showing just the data used for data quality calculations or all the data recorded during validation. See [Button options](#button-options). Default hotkey: `c`.|
|||
|`settings.UI.cal.errMsg.string`|String to display when the Tobii calibration functions inform that calibration was unsuccessful.|
|`settings.UI.cal.errMsg.font`|See [Text options](#text-options).|
|`settings.UI.cal.errMsg.size`|See [Text options](#text-options).|
|`settings.UI.cal.errMsg.color`|See [Text options](#text-options).|
|`settings.UI.cal.errMsg.style`|See [Text options](#text-options).|
|`settings.UI.cal.errMsg.wrapAt`|See [Text options](#text-options).|
|||
|`settings.UI.val.eyeColors`|Colors to use for plotting the collected validation data for the left and right eye on the validation result screen. Provide as a two-element cell array, `{leftEyeColor,rightEyeColor}`, where each color is RGB (0-255).|
|`settings.UI.val.bgColor`|RGB (0-255) background color for validation result screen.|
|`settings.UI.val.fixBackSize`|Size (pixels) of large circle in fixation crosses denoting the validation point positions.|
|`settings.UI.val.fixFrontSize`|Size (pixels) of small circle in fixation cross denoting the validation point positions.|
|`settings.UI.val.fixBackColor`|Color (RGB, 0-255) of large circle in fixation cross denoting the validation point positions.|
|`settings.UI.val.fixFrontColor`|Color (RGB, 0-255) of small circle in fixation cross denoting the validation point positions.|
|`settings.UI.val.onlineGaze.eyeColors`|Colors to use for displaying online gaze location of the left and right eye. For format, see `settings.UI.val.eyeColors`.|
|`settings.UI.val.onlineGaze.fixBackSize`|Size (pixels) of large circle in fixation crosses shown when online gaze display is active.|
|`settings.UI.val.onlineGaze.fixFrontSize`|Size (pixels) of small circle in fixation cross shown when online gaze display is active.|
|`settings.UI.val.onlineGaze.fixBackColor`|Color (RGB, 0-255) of large circle in fixation cross shown when online gaze display is active.|
|`settings.UI.val.onlineGaze.fixFrontColor`|Color (RGB, 0-255) of small circle in fixation cross shown when online gaze display is active.|
|`settings.UI.val.avg.text.font`|Font for rendering information about validation data quality averaged over the validation points. Should be a monospaced font.|
|`settings.UI.val.avg.text.size`|See [Text options](#text-options).|
|`settings.UI.val.avg.text.color`|See [Text options](#text-options).|
|`settings.UI.val.avg.text.eyeColors`|Colors to use for labeling data quality for the left and right eye. For format, see `settings.UI.val.eyeColors`.|
|`settings.UI.val.avg.text.style`|See [Text options](#text-options).|
|`settings.UI.val.avg.text.vSpacing`|See [Text options](#text-options).|
|`settings.UI.val.hover.bgColor`|RGB (0-255) background color for popup that appears when hovering over a validation point.|
|`settings.UI.val.hover.text.font`|Font for rendering information about validation data for a specific validation point in the hover popup. Should be a monospaced font.|
|`settings.UI.val.hover.text.size`|See [Text options](#text-options).|
|`settings.UI.val.hover.text.color`|See [Text options](#text-options).|
|`settings.UI.val.hover.text.eyeColors`|Colors to use for labeling data quality for the left and right eye. For format, see `settings.UI.val.eyeColors`.|
|`settings.UI.val.hover.text.style`|See [Text options](#text-options).|
|`settings.UI.val.menu.bgColor`|RGB (0-255) background color for calibration selection menu.|
|`settings.UI.val.menu.itemColor`|RGB (0-255) background color for non-selected items in the calibration menu.|
|`settings.UI.val.menu.itemColorActive`|RGB (0-255) background color for selected item in the calibration menu.|
|`settings.UI.val.menu.text.font`|Font for rendering information about a calibration in the calibration selection menu. Should be a monospaced font.|
|`settings.UI.val.menu.text.eyeColors`|Colors to use for labeling data quality for the left and right eye. For format, see `settings.UI.val.eyeColors`.|
|`settings.UI.val.menu.text.size`|See [Text options](#text-options).|
|`settings.UI.val.menu.text.color`|See [Text options](#text-options).|
|`settings.UI.val.menu.text.style`|See [Text options](#text-options).|
|||
|`settings.UI.operator.setup`|A subset of the options in `settings.UI.setup` that controls the look of the operator screen when running in a two-screen setup.|
|`settings.UI.operator.cal`|A subset of the options in `settings.cal` that controls the look of the operator screen when running in a two-screen setup.|
|`settings.UI.operator.val`|A subset of the options in `settings.UI.val` that controls the look of the operator screen when running in a two-screen setup.|

##### Text options
Texts take all or some of the below options:

| Option name | Explanation |
| --- | --- |
|`font`|Font in which to render the string.|
|`size`|Text size at which to render the string.|
|`color`|Color in which to render the string.|
|`style`|Style with which to render the string. The following can ORed together: 0=normal, 1=bold, 2=italic, 4=underline, 8=outline, 32=condense, 64=extend.|
|`vSpacing`|Long strings will be wrapped such that each line is no longer than this many characters.|
|`wrapAt`|Vertical space between lines. 1 is normal spacing.|

##### Button options
Each button takes the below options:

| Option name | Explanation |
| --- | --- |
|`accelerator`|Keyboard key to activate this buttton.|
|`visible`|If false, button will not be shown in the interface. The functionality remains accessible through the accelerator key (see `accelerator`).|
|`string`|Text to be show on the button.|
|`fillColor`|Fill color of the button: RGB (0-255).|
|`edgeColor`|Edge color of the button: RGB (0-255).|
|`textColor`|Color of the text on the button: RGB (0-255).|

The fields `string`, `fillColor`, `edgeColor` and `textColor` can be single entries, 2-element cell array or 3-element cell arrays. This is used to specify different looks for the button when in inactive state, hovered state, and activated state. If a single text or color is provided, this text/look applies to all three button states. If two are provided, the first text/color applies to both the inactive and hovered button states and the second to the activated state. If three are provided, they apply to the inactive, hovered and activated states, respectively. The `string`, `fillColor`, `edgeColor` and `textColor` can have these properties set independently from each other (you could thus provide different strings for the three states, while keeping colors constant over them).

### `Titta`, `Titta.SDK.EyeTracker`, `TittaPy` classes
The below documents the available functions and properties on a `Titta` SDK wrapper class. The functionality below is exposed under the same names in `Titta.SDK.EyeTracker`. The same functionality is also available from a `TittaPy` instance, but in that case all function and property names as well as stream names use `snake_case` names instead of `camelCase`. Furthermore, static functions in the `Titta` class are found at the module level in `TittaPy`.

#### MATLAB discovery and SDK selection

Run `addTittaToPath` after updating. Replace `TittaMex` with `Titta.SDK.EyeTracker`, `TittaMexDummyMode` with `Titta.SDK.DummyEyeTracker`, and `TittaLSL.Sender` and `TittaLSL.Receiver` with `Titta.LSL.Sender` and `Titta.LSL.Receiver`. Existing calls through `EThndl.buffer` remain unchanged.

```matlab
versions = Titta.SDK.getAvailableSDKs();
trackers = Titta.SDK.findAllEyeTrackers();
if ~isempty(trackers)
    selected = trackers(1);
    settings = Titta.getDefaults(selected);
    EThndl = Titta(settings);
    EThndl.init(selected);
end
```

Discovery queries each loadable SDK once, preferring v2. Results for the same serial number are combined. Each result includes the full `SDKVersion`, numeric `SDKMajorVersion`, and the corresponding `address`. The parallel `availableSDKs` and `availableAddresses` arrays retain alternate addresses. To select a specific SDK, call e.g. `Titta.SDK.findAllEyeTrackers(1)`. The ordinary `EThndl.init()` path uses the configured version, retries and discovery fallback.

The `Titta.SDK` namespace also provides `getEyeTrackerFromAddress`, `getSystemTimestamp`, `getAllStreamsString`, `getAllBufferSidesString`, `startLogging`, `getLog` and `stopLogging`. These default to SDK v2 when loadable and otherwise use v1. Address lookup may also try v1 when v2 cannot reach the tracker. Supply an explicit SDK as the last argument to disable fallback. Logging is shared per SDK, so use the same version throughout, e.g. `Titta.SDK.startLogging([],1)`, `Titta.SDK.getLog(false,1)`, `Titta.SDK.stopLogging(1)`. Read the full version from `tracker.SDKVersion` on an instance.

#### Static methods
|Call|Inputs|Outputs|Description|
| --- | --- | --- | --- |
|`findAllEyeTrackers()`||<ol><li>`eyeTrackerList`: An array of structs with information about the connected eye trackers.</li></ol>|Gets the eye trackers that are connected to the system, as listed by the Tobii Pro SDK.|
|`getSDKVersion()` (C++), `tracker.SDKVersion` (MATLAB)||<ol><li>`SDKVersion`: A string containing the version of the Tobii SDK.</li></ol>|Get the version of the Tobii Pro SDK dynamic library that is used by Titta.|
|`getSystemTimestamp()`||<ol><li>`timestamp`: An int64 scalar denoting Tobii system time in microseconds.</li></ol>|Get the current system time through the Tobii Pro SDK.|
|||||
|`startLogging()`|<ol><li>`initialBufferSize`: (optional) value indicating for how many event memory should be allocated</li></ol>|<ol><li>`success`: a boolean indicating whether logging was started successfully</li></ol>|Start listening to the eye tracker's log stream, store any events to buffer.|
|`getLog()`|<ol><li>`clearLogBuffer`: (optional) boolean indicating whether the log buffer should be cleared</li></ol>|<ol><li>`data`: struct containing all events in the log buffer, if available. If not available, an empty struct is returned.</li></ol>|Return and (optionally) remove log events from the buffer.|
|`stopLogging()`|||Stop listening to the eye tracker's log stream.|

#### Construction and initialization
In MATLAB, call `tracker = Titta.SDK.EyeTracker(2)` to select SDK v2, then `tracker.init(address)` to connect. Passing one discovery result directly to `Titta.SDK.EyeTracker` selects the SDK and connects in a single step. In C++ and Python, connect by constructing `Titta(address)` or `EyeTracker(address)` (from `TittaPy_v1` or `TittaPy_v2`) with the tracker address. There is no separate `init()` call.

Multiple instances can be connected to the same eye tracker. Each has its own buffers and starts and stops its own streams, but settings such as the sampling frequency and the calibration belong to the eye tracker and are thus shared.

#### Methods
The following method calls are available on a `Titta` instance:

|Call|Inputs|Outputs|Description|
| --- | --- | --- | --- |
|`init()` (MATLAB only)|<ol><li>`address`: address of the eye tracker to connect to</li></ol>||Connect the Titta class instance to the Tobii eye tracker and prepare it for use.|
|||||
|`getEyeTrackerInfo()`||<ol><li>`eyeTracker`: information about the eyeTracker that Titta is connected to.</li></ol>|Get information about the eye tracker that the Titta instance is connected to.|
|`getTrackBox()`||<ol><li>`trackBox`: track box of the connected eye tracker.</li></ol>|Get the track box of the connected eye tracker (SDK v1 only).|
|`getDisplayArea()`||<ol><li>`displayArea`: display area of the connected eye tracker.</li></ol>|Get the display area of the connected eye tracker.|
|`applyLicenses()`|<ol><li>`licenses`: a cell array of licenses (`char` of `uint8` representations of the license file read in binary mode).</li></ol>|<ol><li>`applyResults`: a cell array of strings indicating whether license(s) were successfully applied.</li></ol>|Apply license(s) to the connected eye tracker.|
|`clearLicenses()`|||Clear all licenses that may have been applied to the connected eye tracker. Refreshes the eye tracker's info, so use `getEyeTrackerInfo()` to check for any updated capabilities.|
|||||
|`hasStream()`|<ol><li>`stream`: a string, possible values: `gaze`, `eyeOpenness`, `eyeImage`, `externalSignal`, `timeSync`, `positioning` and `notification`.</li></ol>|<ol><li>`supported`: a boolean indicating whether the connected eye tracker supports providing data of the requested stream type.</li></ol>|Check whether the connected eye tracker supports providing a data stream of a specified type.|
|`setIncludeEyeOpennessInGaze()`|<ol><li>`include`: a boolean, indicating whether eye openness samples should be provided in the recorded gaze stream or not. Default false.</li></ol>|<ol><li>`previousState`: a boolean indicating the previous state of the include setting.</li></ol>|Set whether calls to start or stop the gaze stream should also start or stop the eye openness stream. An error will be raised if set to true, but the connected eye tracker does not provide an eye openness stream. If set to true, calls to start or stop the eyeOpenness stream will also start or stop the gaze stream. The Tobii Pro Fusion does not provide eye openness at 250 Hz, setting this to true at that frequency also raises an error. When set to false while the gaze stream is running, eye openness is stopped only if it was started together with gaze, not if it was started by a separate `start('eyeOpenness')` call.|
|`start()`|<ol><li>`stream`: a string, possible values: `gaze`, `eyeOpenness`, `eyeImage`, `externalSignal`, `timeSync`, `positioning` and `notification`.</li><li>`initialBufferSize`: (optional) value indicating for how many samples memory should be allocated</li><li>`asGif`: an (optional) boolean that is ignored unless the stream type is `eyeImage`. It indicates whether eye images should be provided gif-encoded (true) or a raw grayscale pixel data (false).</li></ol>|<ol><li>`success`: a boolean indicating whether streaming to buffer was started for the requested stream type</li></ol>|Start streaming data of a specified type to buffer. The default initial buffer size should cover about 30 minutes of recording gaze data at 600Hz, and longer for the other streams. Growth of the buffer should cause no performance impact at all as it happens on a separate thread. To be certain, you can indicate a buffer size that is sufficient for the number of samples that you expect to record. Note that all buffers are fully in-memory. As such, ensure that the computer has enough memory to satify your needs, or you risk a recording-destroying crash.|
|`isRecording()`|<ol><li>`stream`: a string, possible values: `gaze`, `eyeOpenness`, `eyeImage`, `externalSignal`, `timeSync`, `positioning` and `notification`.</li></ol>|<ol><li>`status`: a boolean indicating whether data of the indicated type is currently being streamed to buffer</li></ol>|Check if data of a specified type is being streamed to buffer.|
|`consumeN()`|<ol><li>`stream`: a string, possible values: `gaze`, `eyeOpenness`, `eyeImage`, `externalSignal`, `timeSync`, `positioning` and `notification`.</li><li>`N`: (optional) number of samples to consume from the start of the buffer. Defaults to all.</li><li>`side`: a string, possible values: `start` and `end`. Indicates from which side of the buffer to consume N samples. Default: `start`.</li></ol>|<ol><li>`data`: struct containing data from the requested buffer, if available. If not available, an empty struct is returned.</li></ol>|Return and remove data of the specified type from the buffer. See [the Tobii SDK documentation](https://developer.tobiipro.com/commonconcepts.html) for a description of the fields.|
|`consumeTimeRange()`|<ol><li>`stream`: a string, possible values: `gaze`, `eyeOpenness`, `eyeImage`, `externalSignal`, `timeSync` and `notification`.</li><li>`startT`: (optional) timestamp (Tobii system time, use `Titta.getTimeAsSystemTime()` to convert PTB time to Tobii system time) indicating start of interval for which to return data. Defaults to start of buffer.</li><li>`endT`: (optional) timestamp (Tobii system time, use `Titta.getTimeAsSystemTime()` to convert PTB time to Tobii system time) indicating end of interval for which to return data. Defaults to end of buffer.</li></ol>|<ol><li>`data`: struct containing data from the requested buffer in the indicated time range, if available. If not available, an empty struct is returned.</li></ol>|Return and remove data of the specified type from the buffer. See [the Tobii SDK documentation](https://developer.tobiipro.com/commonconcepts.html) for a description of the fields.|
|`peekN()`|<ol><li>`stream`: a string, possible values: `gaze`, `eyeOpenness`, `eyeImage`, `externalSignal`, `timeSync`, `positioning` and `notification`.</li><li>`N`: (optional) number of samples to peek from the end of the buffer. Defaults to 1.</li><li>`side`: a string, possible values: `start` and `end`. Indicates from which side of the buffer to peek N samples. Default: `end`.</li></ol>|<ol><li>`data`: struct containing data from the requested buffer, if available. If not available, an empty struct is returned.</li></ol>|Return but do not remove data of the specified type from the buffer. See [the Tobii SDK documentation](https://developer.tobiipro.com/commonconcepts.html) for a description of the fields.|
|`peekTimeRange()`|<ol><li>`stream`: a string, possible values: `gaze`, `eyeOpenness`, `eyeImage`, `externalSignal`, `timeSync` and `notification`.</li><li>`startT`: (optional) timestamp (Tobii system time, use `Titta.getTimeAsSystemTime()` to convert PTB time to Tobii system time) indicating start of interval for which to return data. Defaults to start of buffer.</li><li>`endT`: (optional) timestamp (Tobii system time, use `Titta.getTimeAsSystemTime()` to convert PTB time to Tobii system time) indicating end of interval for which to return data. Defaults to end of buffer.</li></ol>|<ol><li>`data`: struct containing data from the requested buffer in the indicated time range, if available. If not available, an empty struct is returned.</li></ol>|Return but do not remove data of the specified type from the buffer. See [the Tobii SDK documentation](https://developer.tobiipro.com/commonconcepts.html) for a description of the fields.|
|`clear()`|<ol><li>`stream`: a string, possible values: `gaze`, `eyeOpenness`, `eyeImage`, `externalSignal`, `timeSync`, `positioning` and `notification`.</li></ol>||Clear the buffer for data of the specified type.|
|`clearTimeRange()`|<ol><li>`stream`: a string, possible values: `gaze`, `eyeOpenness`, `eyeImage`, `externalSignal`, `timeSync` and `notification`.</li><li>`startT`: (optional) timestamp (Tobii system time, use `Titta.getTimeAsSystemTime()` to convert PTB time to Tobii system time) indicating start of interval for which to clear data. Defaults to start of buffer.</li><li>`endT`: (optional) timestamp (Tobii system time, use `Titta.getTimeAsSystemTime()` to convert PTB time to Tobii system time) indicating end of interval for which to clear data. Defaults to end of buffer.</li></ol>||Clear data of the specified type within specified time range from the buffer.|
|`stop()`|<ol><li>`stream`: a string, possible values: `gaze`, `eyeOpenness`, `eyeImage`, `externalSignal`, `timeSync`, `positioning` and `notification`.</li><li>`doClearBuffer`: (optional) boolean indicating whether the buffer of the indicated stream type should be cleared. Gaze and eye openness share a buffer: when the other of these two is still recording, only the data of the stopped stream is removed</li></ol>|<ol><li>`success`: a boolean indicating whether streaming to buffer was stopped for the requested stream type</li></ol>|Stop streaming data of a specified type to buffer.|
|||||
|`enterCalibrationMode()`|<ol><li>`doMonocular`: boolean indicating whether the calibration is monocular or binocular</li></ol>|<ol><li>`hasEnqueuedEnter`: boolean indicating whether a request to enter calibration mode has been sent to worker thread. Will return false if already in calibration mode through a previous call to this interface (it does not detect if other programs/code have put the eye tracker in calibration mode).</li></ol>|Queue request for the tracker to enter into calibration mode.|
|`isInCalibrationMode()`|<ol><li>`throwErrorIfNot`: Optionally throws error if not in calibration mode. Default `false`.</li></ol>|<ol><li>`isInCalibrationMode`: Boolean indicating whether eye tracker is in calibration mode.</li></ol>|Check whether eye tracker is in calibration mode.|
|`leaveCalibrationMode()`|<ol><li>`force`: set to true if you want to be completely sure that the tracker is not in calibration mode after this call: this also ensures calibration mode is left if code other than this interface put the eye tracker into calibration mode</li></ol>|<ol><li>`hasEnqueuedLeave`: boolean indicating whether a request to leave calibration mode has been sent to worker thread. Will return false if force leaving or if not in calibration mode through a previous call to this interface.</li></ol>|Queue request for the tracker to leave the calibration mode.|
|`calibrationCollectData()`|<ol><li>`coordinates`: the coordinates of the point that the participant is asked to fixate, 2-element array with values in the range [0,1]</li><li>`eye`: (optional) the eye for which to collect calibration data. Possible values: `left` and `right`. Required for a monocular calibration</li></ol>||Queue request for the tracker to collect gaze data for a single calibration point.|
|`calibrationDiscardData()`|<ol><li>`coordinates`: the coordinates of the point for which calibration data should be discarded, 2-element array with values in the range [0,1]</li><li>`eye`: (optional) the eye for which collected calibration data should be discarded. Possible values: `left` and `right`. Required for a monocular calibration</li></ol>||Queue request for the tracker to discard any already collected gaze data for a single calibration point.|
|`calibrationComputeAndApply()`|||Queue request for the tracker to compute the calibration function and start using it.|
|`calibrationGetData()`|||Request retrieval of the computed calibration as an (uninterpretable) binary stream.|
|`calibrationApplyData()`|<ol><li>`cal`: a binary stream as gotten through `calibrationGetData()`</li></ol>||Apply the provided calibration data.|
|`calibrationGetStatus()`||<ol><li>`status`: a string, possible values: `NotYetEntered`, `AwaitingCalPoint`, `CollectingData`, `DiscardingData`, `Computing`, `GettingCalibrationData`, `ApplyingCalibrationData` and `Left`</li></ol>|Get the current state of Titta's calibration mechanism.|
|`calibrationRetrieveResult()`||<ol><li>`result`: a struct containing a submitted work item and the associated result, if any compelted work items are available</li></ol>|Get information about tasks completed by Titta's calibration mechanism.|

#### Properties
The following **read-only** properties are available for a Titta instance:

|Property|Description|
| --- | --- |
|`serialNumber`|Get connected eye tracker's serial number.|
|`model`|Get connected eye tracker's model name.|
|`firmwareVersion`|Get connected eye tracker's firmware version.|
|`runtimeVersion`|Get connected eye tracker's runtime version.|
|`address`|Get connected eye tracker's address.|
|`capabilities`|Get connected eye tracker's exposed capabilities.|
|`supportedFrequencies`|Get connected eye tracker's supported sampling frequencies.|
|`supportedModes`|Get connected eye tracker's supported tracking modes.|

The following **settable** properties are available for a Titta instance:

|Property|Description|
| --- | --- |
|`deviceName`|Get or set connected eye tracker's device name.|
|`frequency`|Get or set connected eye tracker's sampling frequency.|
|`trackingMode`|Get or set connected eye tracker's tracking mode.|

### `TalkToProLab` class
#### Static methods
The below method can be called on a TalkToProLab instance or on the TalkToProLab class directly.

|Call|Inputs|Outputs|Description|
| --- | --- | --- | --- |
|`makeAOITag`|<ol><li>`tagName`: The name of the tag</li><li>`groupName`: (optional) the name of the tag group the tag belongs to.</li></ol>|<ol><li>`tag`: The AOI tag.</li></ol>|Generates an AOI tag in the format expected by `TalkToProLab.attachAOIToImage()`.|

#### Construction
An instance of TalkToProLab is constructed by calling `TalkToProLab()` and providing the constructor with the name of the External Presenter project that should be opened in Pro Lab. One optional additional constructor arguments can be provided:
- `IPorFQDN`: this is to indicate the IP or FQDN where the Pro Lab instance can be contacted. Defaults to `'localhost'` for a one-computer setup. If you want to connect to Pro Lab on another computer, specify that computer's IP as this parameter.

Event calls send immediately and wait for a response. They are usually quick, but network delays can affect presentation timing. Send events during intertrial intervals or breaks using the original screen flip timestamps, as in the Pro Lab demos. On a two-computer setup each event call checks whether clock synchronization is due and performs it if needed. The interval increases up to 15 seconds. Synchronization only runs when you send events, so send them regularly throughout the experiment.

The client rejects duplicate stimulus starts and overlaps before transmission. Adjacent stimuli may share a boundary. An omitted end extends a stimulus until the next start. The last stimulus needs an explicit end at finalization. Pro Lab receives the same timestamp for shared boundaries even after clock updates. If rounding or drift would reverse or collapse distinct stimulus boundaries, the client adjusts new timestamps to preserve their order and warns for corrections over 1 ms. Finalization fills explicit gaps with empty media.

Each service connection (`clientClock`, `clientProject`, `clientEP`) has a configurable `responseTimeout` in seconds (default 30). After a timeout, check the operation in Pro Lab before reconnecting.

#### Methods
The following method calls are available on a TalkToProLab instance

|Call|Inputs|Outputs|Description|
| --- | --- | --- | --- |
|`disconnect()`|||Disconnect from Tobii Pro Lab.|
|`getApiVersion()`|Optional service name, `clock` (default), `project` or `externalPresenter`|Version string|Query the specified service.|
|`getProjectInfo()`||Response struct|Get information about the currently open project.|
|`listParticipants()`||Struct array|List participants in the open project.|
|`findParticipant()`|Participant name|Participant ID and matching information, empty if absent|Look up a name without selecting a participant for recording.|
|`listMedia()`||Cell array of structs|List all project media, including items with different metadata fields.|
|`createParticipant()`|<ol><li>`name`: name of the participant to create</li><li>`allowExisting`: (optional) boolean indicating what to do if a participant with the provided name already exists in the Tobii Pro Lab project. If false, as error is generated, if true, the already existing participant. This toolbox will not create multiple participants with the same name (case sensitive).</li></ol>|<ol><li>`participantID`: string: a unique ID for identifying the participant in the Pro Lab project</li></ol>|Create a new participant in the Tobii Pro Lab project.|
|`findMedia()`|<ol><li>`name`: name of the media to find (case sensitive)</li><li>`throwWhenNotFound`: (optional) boolean indicating whether an error should be thrown when the requested media is not found. Default: false</li></ol>|<ol><li>`mediaID`: string: a unique ID for identifying the media in the Pro Lab project, or empty if not found</li><li>`mediaInfo`: a struct containing other info about the media</li></ol>|Find media by name in the Tobii Pro Lab project.|
|`uploadMedia()`|<ol><li>`fileNameOrArray`: either full path to a file to upload, or an array of pixel data (NxMx1 or NxMx3). Understood media types when a filename is provided are `bmp`, `jpg`, `jpeg`, `png`, `gif`, `mp4` and `avi`</li><li>`name`: name to store the media under</li></ol>|<ol><li>`mediaID`: string: a unique ID for identifying the media in the Pro Lab project</li><li>`wasUploaded`: a boolean indicated whether the media was uploaded (true) or whether media with the same name already existed in the Pro Lab project (false, not overwritten)</li></ol>|Upload media to the Tobii Pro Lab project.|
|`attachAOIToImage`|<ol><li>`mediaName`: name of the media to define an AOI for</li><li>`aoiName`: name of the AOI</li><li>`aoiColor`: color in which to show the AOI in Pro Lab (RGB, 0-255)</li><li>`vertices`: 2xN matrix of vertices of the AOI</li><li>`tags`: array-of-structs defining tags to attach to the AOI. Use the static function `TalkToProLab.makeAOITag` to create the structs</li></ol>||Define an AOI for a specific image media in the Pro Lab project.|
|`attachAOIToVideo`|<ol><li>`mediaName`: name of the media to define an AOI for</li><li>`aoiName`: name of the AOI</li><li>`aoiColor`: color in which to show the AOI in Pro Lab (RGB, 0-255)</li><li>`key_frame_vertices`: a struct-array, with each element containing the following three fields: `is_active`: boolean (true/false) indicating whether the AOI is active from this frame onward (until the next key frame). `time`: integer (microseconds) locating the keyframe in time. `vertices`: vertices describing the AOI (should be a 2xN matrix, with the same N for all key frames)</li><li>`tags`: array-of-structs defining tags to attach to the AOI. Use the static function `TalkToProLab.makeAOITag` to create the structs</li></ol>||Define an AOI for a specific video media in the Pro Lab project.|
|||||
|`getExternalPresenterState()`||<ol><li>`EPState`: string indicating the state of the external presenter service in Pro Lab: `unmet` (requirements to start recording are not met), `ready`, `recording` or `awaits_finalization` (recording was stopped)</li></ol>|Get the state of the external presenter service in Pro Lab.|
|`startRecording()`|<ol><li>`name`: name by which the recording will be identified in Pro Lab</li><li>`scrWidth`: width of the screen in pixels</li><li>`scrHeight`: height of the screen in pixels</li><li>`scrLatency`: (optional) delay between drawing commands being issued and the image actually appearing on the screen, in microseconds (whole number, 0-150000)</li><li>`skipStateCheck`: boolean (optional) if true, checking whether Pro Lab is in the expected state is skipped</li></ol>|<ol><li>`recordingID`: string: a unique ID for identifying the recording in the Pro Lab project</li></ol>|Tell Pro Lab to start a recording.|
|`stopRecording()`|||Stop a currently ongoing recording of Tobii Pro Lab.|
|`finalizeRecording()`|||Finalize the stopped recording in Tobii Pro Lab. Note: after this call, you must still click ok in the Pro Lab user interface.|
|`discardRecording()`|||Discard (remove) the stopped recording in Tobii Pro Lab. This has to be acknowledged by pressing a button in Pro Lab before a new recording can be started.|
|||||
|`sendStimulusEvent()`|<ol><li>`mediaID`: unique identifier by which shown media stimulus is identified in Pro Lab</li><li>`mediaPosition`: location of the stimulus on screen in pixels, format: `[left top right bottom]`. Rounded to whole pixels</li><li>`startTimeStamp`: timestamp at which stimulus presentation started (in local time, in seconds, as provided by PsychToolbox)</li><li>`endTimeStamp`: (optional) timestamp of when presentation of this stimulus ended (in local time, in seconds, as provided by PsychToolbox). If empty, it is assumed stimulus remained on screen until start of the next stimulus</li><li>`background`: color of background (RGB: 0-255) on top of which stimulus was shown</li></ol>||Inform Pro Lab when and where a media (stimulus) was shown.|
|`sendCustomEvent()`|<ol><li>`timeStamp`: (optional) timestamp at which event occured (in local time, in seconds, as provided by PsychToolbox). If empty, current time is taken as event time</li><li>`eventType`: string: event type name</li><li>`value`: (optional) string, the value of the event</li></ol>||Add an event to Pro Lab's timeline.|

#### Properties
The following read-only properties are available for a TalkToProLab instance:

|Property|Description|
| --- | --- |
|`projectID`|The GUID indentifying the project opened in Pro Lab.|
|`participantID`|Filled by `TalkToProLab.createParticipant()`. The GUID indentifying the participant for which a recording will be created in Pro Lab.|
|`recordingID`|Filled by `TalkToProLab.startRecording()`. The GUID indentifying the current recording in Pro Lab.|
|`clientClock`|Websocket interface to the clock API of Tobii Pro Lab.|
|`clientProject`|Websocket interface to the project API of Tobii Pro Lab.|
|`clientEP`|Websocket interface to the external presenter API of Tobii Pro Lab.|
|`isTwoComputerSetup`|Boolean indicating whether Pro Lab is running on the same computer as this code (`false`) or another computer (`true`). Determined by means of the `IPorFQDN` argument provided to the constructor.|
