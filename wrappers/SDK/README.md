[![Downloads](https://static.pepy.tech/badge/tittapy)](https://pepy.tech/project/tittapy)
[![Citation Badge](https://img.shields.io/endpoint?url=https%3A%2F%2Fapi.juleskreuer.eu%2Fcitation-badge.php%3Fshield%26doi%3D10.3758%2Fs13428-020-01358-8&color=blue)](https://scholar.google.com/citations?view_op=view_citation&citation_for_view=uRUYoVgAAAAJ:J_g5lzvAfSwC)
[![PyPI Latest Release](https://img.shields.io/pypi/v/TittaPy.svg)](https://pypi.org/project/TittaPy/)
[![image](https://img.shields.io/pypi/pyversions/TittaPy.svg)](https://pypi.org/project/TittaPy/)
[![DOI](https://zenodo.org/badge/DOI/10.3758/s13428-020-01358-8.svg)](https://doi.org/10.3758/s13428-020-01358-8)

Usage instructions for using the Titta class (through its Titta.SDK.EyeTracker and TittaPy interfaces) are found in [the Titta documentation](https://github.com/dcnieho/Titta/blob/master/readme.md#titta-tittasdkeyetracker-tittapy-classes).

## Building the mex files
Run `makeTittaMex.m` to build the mex file. You have to do this first if you want to use Titta from Octave, mex files for Octave are no longer bundled with Titta. However, it should be as simple as running that function once, since everything needed is contained in this repository. Mex files for MATLAB (Windows and Linux) are provided in this repository.

32-bit builds are no longer supported on Windows (they have never been on Linux). The last version of Titta/TittaMex supporting 32-bit Matlab is [available here](https://github.com/dcnieho/Titta/releases/tag/last_32bit_version).

For building the Linux mex file the default gcc version 11.2.0 included with Ubuntu 22.04 was used.
(The mex file currently does not build with gcc 9.3.0 provided in the mingw64 distribution that comes with Octave 6.4.0 on Windows.)
For compatibility with an earlier version of Ubuntu, either install the right GLIBCXX version or recompile following the instructions here. See [this issue](https://github.com/dcnieho/Titta/issues/40) for more information.

## Working on the source
The shared [Titta.sln](../Titta.sln) solution is to be opened and built with Visual Studio 2022 (last tested with version 17.8.4).

### Required environment variables
Some environment variables must be set when working on the code or building it from Visual Studio. Here are the values i used (at the time of writing):
- `MATLAB_ROOT`: `C:\Program Files\MATLAB\R2023b`
- `PYTHON_ROOT`: `C:\Program Files\PsychoPy`

## Dependencies
### [readerwriterqueue](https://github.com/cameron314/readerwriterqueue)
readerwriterqueue located at `deps/include/readerwriterqueue` is required for compiling Titta. Make sure you clone the Titta repository including all submodules so that this dependency is available.

### [Tobii Pro SDK](https://www.tobiipro.com/product-listing/tobii-pro-sdk/)
To update the Tobii Pro C SDK used to build Titta against, you need to manually put the some files in the right place.
1. Before you do so, for Windows, the `tobii_research.dll` needs to be renamed to `tobii_research_v2.dll` (N.B. version 1 is static, you'll never have to update this) not clash with the dll for SDK version 1.x. To do so, open an x64 Native tools command prompt for Visual Studio and run the `tools\change_dll_name.py` script on the downloaded dll.
2. And before you do so, for Linux, the soname for `tobii_research.so.2.x.x` needs to be changed to `tobii_research.so.2` as it is not interchangable with `tobii_research.so.1` and we need to ensure the right version is loaded (N.B. version 1 is static, you'll never have to update `tobii_research.so.1.11.0`). To do so, issue: `patchelf --set-soname libtobii_research.so.2 libtobii_research.so.2.x.x`, where `libtobii_research.so.2.x.x` is the file to modify.
3. The \*.h include files are placed in `\wrappers\SDK\deps\include\SDKv2` (you don't need to touch `\SDKv1`, it won't be updated).
4. The Windows `tobii_research_v2.lib` link library generated in step 1 is placed in `\wrappers\SDK\deps\lib`.
5. Put the runtime DLLs, shared objects and dylibs in `+Titta/+mex` at the repository root, alongside `sdk_v1` and `sdk_v2`. Preserve the relative major-version and unversioned symlinks for Linux and macOS. The LSL binaries share these libraries.

### [PsychoPy](https://www.psychopy.org/) and [nanobind](https://github.com/wjakob/nanobind)
The Python wrapper is built as a native extension. The following steps configure Visual Studio to use the same Python environment and nanobind headers as the packaging build:
1. Make sure the PsychoPy version you want to work with is installed.
2. Make sure the `PYTHON_ROOT` environment variable is set to the location of your PsychoPy installation.
3. Install nanobind 3.1 or newer in the root folder of your PsychoPy installation: execute `python -m pip install "nanobind>=3.1.0"`.
4. As per [here](https://docs.microsoft.com/en-us/visualstudio/python/working-with-c-cpp-python-in-visual-studio?view=vs-2019#prerequisites), make sure you have the Python Development workload for visual studio installed. Note however that you can unselect the Python 3 installation, the web tools and the miniconda installation that it by default installs, as we will be using the PsychoPy installation's Python environment. Check the "Python native development tools" option.

## Set up the Python environment for Visual Studio Python integration
Last, visual studio needs to be able to find your PsychoPy's Python environment. To do so, add a new Python environment, choose existing environment, and point it to the root of your PsychoPy install. In my case, that is `C:\Program Files\PsychoPy`.

### Enabling native debugging
To be able to debug both the Python and C++ side of things with PsychoPy, you must install the debug symbols for the Python installation. This is done through the installer normally, but we don't have an option to do that with PyschoPy. So we have to add them manually. Here's how:
1. For 64-bit Python 3.10 or newer, navigate to the matching [Windows download location](https://www.python.org/downloads/windows/).
2. Download all `*_d.msi` and `*_pdb.msi` files there (might be overkill, but better have them all).
3. Open a cmd with admin privileges, navigate to your download location.
4. Execute for each file a command like: `core_d.msi TARGETDIR="C:\Program Files\PsychoPy"`, where the `TARGETDIR` is set to the location of your PsychoPy installation.
