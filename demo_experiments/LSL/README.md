This folder contains an example of using the TittaLSL extension to Titta for building an experiment where data from an eye tracker is streamed in real-time accross a local network. run it by running `readme_master.m` on a computer and running `readme.m` on at least two computers. We will call these latter computers, that are running `readme.m`, the clients. Client computers should have an eye tracker [supported by Titta](https://github.com/dcnieho/titta?tab=readme-ov-file#usage) connected. 

What happens in the scripts is that the clients connect to the master. From the master, the command can be given by the operator to start running the experiments, once they see enough clients have connected. A calibration screen will then appear on the clients. After calibration, the clients report back the accuracy of their calibrations as assessed through validation. The master then tells each client which other clients to connect to. Each client starts a TittaLSL stream to make their gaze data available over the network and then connects to the gaze streams of the other clients that they were told to connect to. Once this is all done, each client informs the master that they are ready to start the experiment. Once the all clear has been received from all clients, the operator at the master computer can start the task on all clients by pressing a key on the keyboard.

The participants at the client computers then perform a search task (find Wally) and are asked to press the spacebar once they have found Wally. If Wally is found (or the maximum search time of 20s is exceeded), the clients report the task result back to the master and exit. The master reports on the search time of each client and also exits.

Note that a Python version of this script is also available [for Titta 3 for Python](/python/demos/lsl/README.md), and [in the form of `read_me_LSL.py` and `read_me_LSL_master.py`](https://github.com/marcus-nystrom/Titta/tree/master/playground) for version 2. These Python versions are interoperable with the MATLAB version. You can freely mix Python and MATLAB clients and masters.

Each client saves `t.mat` and any screenshots beside [readme.m](readme.m). Run [showGaze.m](../../demo_analysis/LSL/showGaze.m) to replay the recording.

Press Escape to cancel a connection or message wait. Each wait defaults to 300 seconds. Adjust the timeout in both scripts for longer calibration or setup sessions.

## MATLAB LSL installation

The experiment uses [liblsl-Matlab](https://github.com/labstreaminglayer/liblsl-Matlab) for communication between the clients and the master. From the repository root, initialize the pinned copy with `git submodule update --init -- demo_experiments/LSL/liblsl_Matlab`. If you installed Titta from the MATLAB ZIP, download liblsl-Matlab separately and put it in `demo_experiments/LSL/liblsl_Matlab`.

Follow the [liblsl-Matlab build instructions](https://github.com/labstreaminglayer/liblsl-Matlab#from-source) on each computer. If the first call to `lsl_loadlib` downloads dependencies but fails to load the library, configure a MATLAB C++ compiler and build the MEX files as described there.
