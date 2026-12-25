[![Downloads](https://static.pepy.tech/badge/tittalslpy)](https://pepy.tech/project/tittalslpy)
[![PyPI Latest Release](https://img.shields.io/pypi/v/TittaLSLPy.svg)](https://pypi.org/project/TittaLSLPy/)
[![image](https://img.shields.io/pypi/pyversions/TittaLSLPy.svg)](https://pypi.org/project/TittaLSLPy/)
[![Citation Badge](https://img.shields.io/endpoint?url=https%3A%2F%2Fapi.juleskreuer.eu%2Fcitation-badge.php%3Fshield%26doi%3D10.3758%2Fs13428-025-02714-2&color=blue)](https://scholar.google.com/citations?view_op=view_citation&citation_for_view=uRUYoVgAAAAJ:J-pR_7NvFogC)
[![DOI](https://zenodo.org/badge/DOI/10.3758/s13428-025-02714-2.svg)](https://doi.org/10.3758/s13428-025-02714-2)

# TittaLSL
The TittaLSL tool is an extension to [Titta (and its Titta.SDK.EyeTracker and TittaPy wrappers)](/readme.md#titta-tittasdkeyetracker-tittapy-classes). It allows to stream data from Tobii eye trackers in Titta's format using Lab Streaming Layer and to receive such data and access it through an API that is identical to that of Titta. That allows handling local and remote eye tracker data sources in a uniform manner, making it possible to design interesting experiments using multiple eye trackers.

TittaLSL is a C++ library that can be compiled and used as a static library without Matlab/Octave or Python. However, MATLAB and Python wrappers are also provided in the form of Titta.LSL and TittaLSLPy, respectively.

In comparison to the the [Lab Streaming Layer TobiiPro Connector](https://github.com/labstreaminglayer/App-TobiiPro), Titta LSL provides access to all gaze data fields instead of only gaze position on the screen, as well as the eye image, external signal, time synchronization, positioning and notification streams. Samples are furthermore properly timestamped using the timestamps from the eye tracker, where possible (all streams except for the positioning stream, which doesn't have timestamps).

When using TittaLSL, please cite the following paper:
[Niehorster, D.C., Nyström, M. (2025). TittaLSL: A toolbox for creating networked eye-tracking experiments in Python and MATLAB with Tobii eye trackers. Behavior Research Methods. doi: 10.3758/s13428-025-02714-2](https://doi.org/10.3758/s13428-025-02714-2)

In MATLAB, `Titta.LSL.Sender` accepts a connected Titta instance, a connected `Titta.SDK.EyeTracker`, a discovery result, or an address. Passing the instance or discovery result selects its SDK and address together. Use `Titta.LSL.getStreams`, `Titta.LSL.getAllStreamsString`, `Titta.LSL.getLSLVersion` and `Titta.LSL.getTobiiSDKVersion` without creating an instance.

See the [networked MATLAB experiment](../../demo_experiments/LSL/README.md) and its [gaze replay script](../../demo_analysis/LSL/showGaze.m).

## The `TittaLSL`, `Titta.LSL` and `TittaLSLPy` classes
The functionality of TittaLSL is divided over two classes, `Sender` for making eye tracker data available on the network (AKA an outlet in Lab Streaming Layer terminology) and `Receiver` for recording from TittaLSL data streams available on the network (AKA an inlet). The below documents the available methods of these classes. The functionality below is exposed under the same names in MATLAB as `Titta.LSL.Sender` and `Titta.LSL.Receiver`, respectively. The same functionality is also available from `TittaLSLPy.Sender` and `TittaLSLPy.Receiver` instances, but in that case all function and property names as well as stream names use `snake_case` names instead of `camelCase`. In C++ all below functions and classes are in the `TittaLSL` namespace. See [here for example C++ code](/wrappers/LSL/cppLSLTest/main.cpp) using the library, and [here for example Python code](/wrappers/LSL/TittaLSLPy/test.py).

### Eye images

On a tracker with eye image support, call `sender.create('eye_image')` in Python or `sender.create('eyeImage')` in MATLAB to send raw images. For GIF data use `sender.create('eye_image', as_gif=True)` in Python or `sender.create('eyeImage', [], true)` in MATLAB. In C++ use `sender.create(Titta::Stream::EyeImage, true, true)` for GIF. Pausing and resuming preserves the encoding. Destroy and recreate the outlet to change it.

Resolution can change during recording. Python returns a list of `uint8` arrays, each shaped `(height, width)` for raw images or one-dimensional for GIF bytes. MATLAB returns one column of bytes per frame when layouts and sizes match, otherwise a cell array. Use each raw frame's `width` and `height` to reshape it. Both wrappers retain the SDK image metadata and timestamps alongside the remote and local system timestamps.

The inlet and outlet each buffer 32 samples in liblsl. The receiver initially reserves space for 256 frame records and grows as needed. Consume or clear frames regularly to limit memory use.

#### Eye image wire format

`Tobii_eyeImage` has type `EyeImage` and one irregular-rate binary string channel. Each sample contains a 32-byte little-endian header followed by exactly one image. Its LSL timestamp is the sender's SDK system timestamp in seconds, on macOS converted to the LSL clock.

| Byte offset | Type | Contents |
| --- | --- | --- |
| 0 | uint8 | Version (1) |
| 1 | uint8 | Flags (bit 0 set for GIF, other bits zero) |
| 2-4 | uint8 each | SDK image type, camera ID, region ID |
| 5-6 | uint8 each | Bits and padding bits per pixel |
| 7 | uint8 | Reserved (zero) |
| 8, 16 | int64 each | Device and system timestamps in microseconds |
| 24, 26 | uint16 each | Width and height |
| 28, 30 | uint16 each | Region top and left |

Raw frames use one byte per pixel including padding. GIF frames set the pixel format, width and height fields to zero and carry the SDK's encoded bytes unchanged.

### Notifications

Call `sender.create('notification')` in Python or MATLAB, or `sender.create(Titta::Stream::Notification)` in C++. The outlet sends events as they occur. MATLAB also exposes `hasNotificationStream` and `streamingNotification`.

Receivers return the same notification fields as the local SDK wrapper, plus remote and local system timestamps. For example, a frequency change carries the new frequency in Hz, a display area change carries the dimensions and four corners, and a device fault or warning carries text. Other events have no payload. SDK v1 has a track box event and SDK v2 has a stream buffer overflow event. A receiver reports an event unavailable in its SDK as unknown.

#### Notification wire format

`Tobii_notification` has type `Notification` and one irregular-rate binary string channel. Each sample starts with a 12-byte little-endian header. Byte 0 is the version (1), byte 1 contains flags (zero), byte 2 is the event ID, and byte 3 is reserved (zero). Bytes 4 through 11 contain the signed 64-bit SDK system timestamp in microseconds. The LSL timestamp uses the same time in seconds, on macOS converted to the LSL clock.

| ID | Event | Payload |
| --- | --- | --- |
| 0 | Unknown | None |
| 1, 2 | Connection lost, restored | None |
| 3, 4, 5 | Calibration mode entered, left, calibration changed | None |
| 6 | Display area changed | 14 float32 values giving height, width, then XYZ for bottom left, bottom right, top left and top right |
| 7 | Gaze output frequency changed | One float32 |
| 8 | Eye tracking mode changed | None |
| 9, 10 | Device faults, warnings | Up to 512 text bytes without a terminating NUL |
| 11 | Track box changed (SDK v1) | None |
| 12 | Stream buffer overflow (SDK v2) | None |

### Free functions
|Call|Inputs|Outputs|Description|
| --- | --- | --- | --- |
|`getTobiiSDKVersion()`||<ol><li>`SDKVersion`: A string containing the version of the Tobii SDK.</li></ol>|Get the version of the Tobii Pro SDK dynamic library that is used by TittaLSL.|
|`getLSLVersion()`||<ol><li>`LSLVersion`: An int32 scalar denoting the version of Lab Streaming Layer.</li></ol>|Get the version of the Lab Streaming Layer dynamic library that is used by TittaLSL.|

### Construction and initialization
|Call|Inputs|Notes|
| --- | --- | --- |
|`TittaLSL::Sender()` (C++)<br>`Titta.LSL.Sender()` (MATLAB)<br>`TittaLSLPy.Sender` (Python)|<ol><li>`address`: address of the eye tracker to be made available on the network. A list of connected eye trackers and their addresses can be obtained in MATLAB with [`Titta.SDK.findAllEyeTrackers()`](/readme.md#titta-tittasdkeyetracker-tittapy-classes).</li></ol>||
|`TittaLSL::Receiver()` (C++)<br>`Titta.LSL.Receiver()` (MATLAB)<br>`TittaLSLPy.Receiver` (Python)|<ol><li>`streamSourceID`: Source ID of LSL stream to record from. Must be a TittaLSL stream.</li><li>`initialBufferSize`: (optional) value indicating for how many samples memory should be allocated.</li><li>`doStartRecording`: (optional) value indicating whether recording from the stream should immediately be started.</li></ol>|The default gaze buffer initially reserves 65,536 samples (about 109 seconds at 600 Hz). It grows as needed on the receiver thread. To be certain, you can indicate a buffer size that is sufficient for the number of samples that you expect to record. Note that all buffers are fully in-memory. As such, ensure that the computer has enough memory to satify your needs, or you risk a recording-destroying crash.|

### Methods
The following method calls are available on a `Titta.LSL.Sender` instance:

|Call|Inputs|Outputs|Description|
| --- | --- | --- | --- |
|`getEyeTracker()`||<ol><li>`eyeTracker`: information about the eyeTracker that TittaLSL is connected to.</li></ol>|Get information about the eye tracker that the TittaLSL instance is connected to and will stream data from.|
|`create()`|<ol><li>`stream`: a string, possible values: `gaze`, `eyeImage`, `externalSignal`, `timeSync`, `positioning` and `notification`.</li><li>`doStartSending`: a boolean (optional), indicating whether sending of data for this stream should be started upon its creation. Default true.</li><li>`asGif` requests GIF data for the eye image stream (optional, default false). Ignored for other streams.</li></ol>|<ol><li>`success`: a boolean indicating whether the stream was created. May be false if the stream was already created.</li></ol>|Create a stream providing data of a specified type on the network.|
|`hasStream()`|<ol><li>`stream`: a string, possible values: `gaze`, `eyeImage`, `externalSignal`, `timeSync`, `positioning` and `notification`.</li></ol>|<ol><li>`hasStream`: a boolean indicating whether the indicated stream type is being made available on the network.</li></ol>|Check whether the specified stream type from the connected eye tracker is being made available on the network.|
|`start()`|<ol><li>`stream`: a string, possible values: `gaze`, `eyeImage`, `externalSignal`, `timeSync`, `positioning` and `notification`.</li></ol>||Start sending data of a specified type on the network. Can be used for resuming a paused stream.|
|`setIncludeEyeOpennessInGaze()`|<ol><li>`include`: a boolean, indicating whether eye openness samples should be provided in the sent gaze stream or not. Default false.</li></ol>||Set whether calls to start or stop providing the gaze stream will include data from the eye openness stream. An error will be raised if set to true, but the connected eye tracker does not provide an eye openness stream.|
|`isStreaming()`|<ol><li>`stream`: a string, possible values: `gaze`, `eyeImage`, `externalSignal`, `timeSync`, `positioning` and `notification`.</li></ol>|<ol><li>`streaming`: a boolean indicating whether data is being streamed for the indicated stream type. False if data sending is paused for the stream.</li></ol>|Check whether data is being streamed from the connected eye tracker for the specified stream type.|
|`stop()`|<ol><li>`stream`: a string, possible values: `gaze`, `eyeImage`, `externalSignal`, `timeSync`, `positioning` and `notification`.</li></ol>||Stop streaming data of a specified type on the network. Can be used for resuming a paused stream.|
|`destroy()`|<ol><li>`stream`: a string, possible values: `gaze`, `eyeImage`, `externalSignal`, `timeSync`, `positioning` and `notification`.</li></ol>||Stop providing data of a specified type on the network and destroy the stream.|


The following static calls are available for `Titta.LSL.Receiver`:
|Call|Inputs|Outputs|Description|
| --- | --- | --- | --- |
|`GetStreams()`|<ol><li>`stream`: (optional) string, possible values: `gaze`, `eyeImage`, `externalSignal`, `timeSync`, `positioning` and `notification`. If provided, only streams of this type are discovered on the network.</li><li>`timeout`: double, duration for LSL to search for streams. Default 1s.</li></ol>|<ol><li>`streamInfoList`: list of objects containing info about discovered streams.</li></ol>|Discover what TittaLSL streams are available on the network.|

The following method calls are available on a `Titta.LSL.Receiver` instance. Note that samples provided by the `consume*()` and `peek*()` functions are almost identical to those provided by their namesakes in `Titta` for a local eye tracker. The only difference is that the samples provided by TittaLSL have two extra fields, `remoteSystemTimeStamp` and `localSystemTimeStamp`. `remoteSystemTimeStamp` is the timestamp as provided by the Tobii SDK on the system where the eye tracker is connected. `localSystemTimeStamp` is the same timestamp, but expressed in the clock of the receiving machine. This local time is computed by using the offset provided by Lab Streaming Layer's `time_correction` function for the stream that the receiver is connected to. On macOS, Lab Streaming Layer and the Tobii SDK use different clocks. There the sender converts the timestamps of its samples to Lab Streaming Layer's clock, so `remoteSystemTimeStamp` of samples sent from a Mac is on that clock. Other system times in a sample, such as those of `timeSync`, stay on the Tobii SDK's clock. A receiver on a Mac converts `localSystemTimeStamp` to the Tobii SDK's clock. See [the Tobii SDK documentation](https://developer.tobiipro.com/commonconcepts.html) for a description of the other fields.

|Call|Inputs|Outputs|Description|
| --- | --- | --- | --- |
|`getInfo()`||<ol><li>`info`: object containing info about the remote stream.</li></ol>|Get info about the connected remote stream.|
|`getType()`||<ol><li>`stream`: a stream indicating what type of data this remote source provides. Possible values: `gaze`, `eyeImage`, `externalSignal`, `timeSync`, `positioning` and `notification`.</li></ol>|Get data type provided by the remote stream.|
|`start()`|||Start recording data from this remote stream to buffer.|
|`isRecording()`||<ol><li>`status`: a boolean indicating whether data of the indicated type is currently being recorded to the buffer.</li></ol>|Check if data from this remote stream is being recorded to buffer.|
|`consumeN()`|<ol><li>`N`: (optional) number of samples to consume from the start of the buffer. Defaults to all.</li><li>`side`: a string, possible values: `start` and `end`. Indicates from which side of the buffer to consume N samples. Default: `start`.</li></ol>|<ol><li>`data`: struct containing data from the requested buffer, if available. If not available, an empty struct is returned.</li></ol>|Return and remove data from the buffer. See [the Tobii SDK documentation](https://developer.tobiipro.com/commonconcepts.html) for a description of the fields.|
|`consumeTimeRange()`|<ol><li>`startT`: (optional) timestamp indicating start of interval for which to return data. Defaults to start of buffer.</li><li>`endT`: (optional) timestamp indicating end of interval for which to return data. Defaults to end of buffer.</li><li>`timeIsLocalTime`: (optional) boolean value indicating whether time provided `startT` and `endT` parameters are in local system time (true, default) or remote time (false).</li></ol>|<ol><li>`data`: struct containing data from the requested buffer in the indicated time range, if available. If not available, an empty struct is returned.</li></ol>|Return and remove data from the buffer. See [the Tobii SDK documentation](https://developer.tobiipro.com/commonconcepts.html) for a description of the fields.|
|`peekN()`|<ol><li>`N`: (optional) number of samples to peek from the end of the buffer. Defaults to 1.</li><li>`side`: a string, possible values: `start` and `end`. Indicates from which side of the buffer to peek N samples. Default: `end`.</li></ol>|<ol><li>`data`: struct containing data from the requested buffer, if available. If not available, an empty struct is returned.</li></ol>|Return but do not remove data from the buffer. See [the Tobii SDK documentation](https://developer.tobiipro.com/commonconcepts.html) for a description of the fields.|
|`peekTimeRange()`|<ol><li>`startT`: (optional) timestamp indicating start of interval for which to return data. Defaults to start of buffer.</li><li>`endT`: (optional) timestamp indicating end of interval for which to return data. Defaults to end of buffer.</li><li>`timeIsLocalTime`: (optional) boolean value indicating whether time provided `startT` and `endT` parameters are in local system time (true, default) or remote time (false).</li></ol>|<ol><li>`data`: struct containing data from the requested buffer in the indicated time range, if available. If not available, an empty struct is returned.</li></ol>|Return but do not remove data from the buffer. See [the Tobii SDK documentation](https://developer.tobiipro.com/commonconcepts.html) for a description of the fields.|
|`clear()`|||Clear the buffer.|
|`clearTimeRange()`|<ol><li>`startT`: (optional) timestamp indicating start of interval for which to clear data. Defaults to start of buffer.</li><li>`endT`: (optional) timestamp indicating end of interval for which to clear data. Defaults to end of buffer.</li><li>`timeIsLocalTime`: (optional) boolean value indicating whether time provided `startT` and `endT` parameters are in local system time (true, default) or remote time (false).</li></ol>||Clear data within specified time range from the buffer.|
|`stop()`|<ol><li>`doClearBuffer`: (optional) boolean indicating whether the buffer of the indicated stream type should be cleared.</li></ol>||Stop recording data from this remote stream to buffer.|



## Working on the source
The enclosed Visual Studio project files can be opened using [Titta.sln](../Titta.sln). It is to be opened and built with Visual Studio 2022 (last tested with version 17.8.4).

### Building the mex files
Run `makeTittaLSLMex.m` to build the mex file. You have to do this first if you want to use Titta from Octave, mex files for Octave are no longer bundled with Titta. However, it should be as simple as running that function once, since everything needed is contained in this repository. Mex files for MATLAB (Windows and Linux) are provided in this repository.

For building the Linux mex file the default gcc version 11.2.0 included with Ubuntu 22.04 was used.
For compatibility with an earlier version of Ubuntu, either install the right GLIBCXX version or recompile following the instructions here. See [this issue](https://github.com/dcnieho/Titta/issues/40) for more information.

### Required environment variables
Some environment variables must be set when working on the code or building it from Visual Studio. Here are the values i used (at the time of writing):
- `MATLAB_ROOT`: `C:\Program Files\MATLAB\R2023b`
- `PYTHON_ROOT`: `C:\Program Files\PsychoPy`

### Dependencies
#### [Lab Streaming Layer library](https://github.com/sccn/liblsl)
To update the Lab Streaming Layer library used to build TittaLSL against, you need to manually put the some files in the right place:
1. The \*.h include files are placed in `\wrappers\LSL\deps\include`
2. The Windows `lsl.lib` link library is placed in `\wrappers\LSL\deps\lib`.
3. Place the liblsl runtime files in the shared `+Titta/+mex` directory at the repository root, next to `lsl_sdk_v1` and `lsl_sdk_v2`. The suffix refers to the Tobii SDK major version. Both wrappers use the same Tobii runtime files.

#### [Titta](/wrappers/SDK)
TittaLSL also requires Titta and its dependencies to build. The build scripts are set up such that Titta is automatically built. However, ensure to check [Titta's dependencies](/wrappers/SDK/README.md#dependencies) and make sure they are available, or the build will fail.

## Acknowledgements
This project was made possible by funding from the [LMK foundation, Sweden](https://lmkstiftelsen.se/).
