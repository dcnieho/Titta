# Releasing Titta

Run the commands below from the repository root with Git and Python 3.11 or newer. The version and MATLAB packaging tools use only the Python standard library. Do not edit the generated MATLAB functions, MEX version headers or Python version pins by hand.

## Choose a release

[versions.toml](versions.toml) defines two version families. The language implementations in each family share major and minor numbers. A major change breaks an interface, a minor change adds functionality in both languages, and a patch fixes one implementation. The MATLAB ZIP is the distribution unit for all three MATLAB components.

| Change | Command | Release targets |
| --- | --- | --- |
| MATLAB toolbox fix | `python tools/versions.py bump titta-matlab patch` | `titta-matlab` |
| MATLAB SDK fix | `python tools/versions.py bump sdk-matlab patch` | `titta-matlab` |
| MATLAB LSL fix | `python tools/versions.py bump lsl-matlab patch` | `titta-matlab` |
| Fix in either Python wrapper | `python tools/versions.py bump wrappers-python patch` | `wrappers-python` |
| New wrapper feature | `python tools/versions.py bump wrappers minor` | `wrappers-python`, `titta-matlab` |
| Main Python fix, once ported | `python tools/versions.py bump titta-python patch` | `titta-python` |
| New toolbox feature | `python tools/versions.py bump titta minor` | `titta-matlab`, `titta-python` once ported |

Use `major` in place of `minor` for incompatible releases. A family bump resets the patch numbers in that family. The two Python wrappers always share one patch number. The LSL package requires exactly the matching TittaPy release.

**Each MATLAB wrapper bump also increments the main MATLAB patch.** For example, from the initial 3.0.0 bundle, `bump sdk-matlab patch` yields SDK 2.2.1, LSL 2.2.0 and MATLAB 3.0.1. Do not bump MATLAB a second time for that fix. For several changes shipped together, edit the counters in `versions.toml` in one pass, incrementing the MATLAB distribution once. If a main MATLAB minor or major bump is already planned, that covers the bundle change. Use `sync` after manual edits.

```sh
python tools/versions.py show
python tools/versions.py sync
python tools/versions.py check
python -m unittest discover -s tools
git diff
git status --short
```

The initial numbers are already set to Titta 3.0.0 and wrappers 2.2.0. The Python port is reserved at 3.0.0. Its workflow requires a project named `titta` with a literal version in `python/pyproject.toml`. Until then, release only the MATLAB toolbox and Python wrappers. Check feature parity before a family release. The checks can enforce version numbers but cannot determine whether the implementations are equivalent.

## Native libraries and builds

When replacing Tobii SDK or liblsl files, update the exact versions in `[native]` in `versions.toml`. Use the four-part SDK version reported by each SDK and the full liblsl release, including patch. Update the development headers, linker inputs, runtime files and relative aliases together. Increment the affected wrapper versions and MATLAB bundle as above. The packager derives the native filenames and the ZIP's `VERSION.txt` from the manifest. Packaging and MATLAB tag creation check the liblsl build tags and the embedded MEX wrapper versions. Both Windows and Linux must have rebuilt binaries. Release smoke tests also call each wrapper's version query. Windows and Linux smoke tests compare the loaded SDK versions with the manifest.

Run the version bump **before** compiling. For native code or interface changes, build on each supported MATLAB platform, with the C++ submodules initialized. In MATLAB, from the repository root, run

```matlab
root = pwd;
run(fullfile(root,'wrappers','SDK','makeTittaMex.m'))
run(fullfile(root,'wrappers','LSL','makeTittaLSLMex.m'))
```

Commit the required release binaries in `+Titta/+mex`. The MATLAB release workflow packages the checked-in binaries. It does not rebuild them. A MATLAB-only change can retain an earlier binary. The generated header records the wrapper version at compile time. Never relabel an old binary to match a MATLAB patch.

```matlab
Titta.getVersion()
Titta.SDK.getVersion()
Titta.LSL.getVersion()
tracker = Titta.SDK.EyeTracker(2);
tracker.SDKVersion
tracker.wrapperVersion
Titta.mex.lsl_sdk_v2('getWrapperVersion')
```

Older SDK binaries that predate the query report `unknown` through the MATLAB wrapper. Use a fresh MATLAB session after replacing a loaded MEX file. Session metadata records the toolbox, SDK wrapper, LSL wrapper, active SDK MEX build and filename. The Tobii SDK version is in `systemInfo.SDKVersion`.

## Check the MATLAB ZIP

```sh
git submodule update --init -- +TalkToProLab/MatlabWebSocket
python tools/package_matlab.py
python -m zipfile -e dist/Titta-MATLAB-3.0.0.zip dist/extracted
```

Substitute the current version and extract to an empty folder. The default package includes only Git-indexed files. For an uncommitted local preview, `python tools/package_matlab.py --include-untracked` also considers untracked files that match the allowlist. Release from a clean checkout. The ZIP and SHA-256 file are in `dist/`. All archive entries are under `Titta/`. Native aliases are materialized as regular files to work with extractors that cannot create symlinks.

```matlab
addpath('tools')
smoke_matlab(fullfile(pwd,'dist','extracted','Titta'))
```

The smoke test needs no tracker or Psychtoolbox. It checks both SDK variants, LSL loading, dummy session metadata and HDF5 saving and reading. The ZIP includes the MATLAB classes, compiled JAR and license from the pinned MatlabWebSocket submodule. It excludes liblsl-Matlab and I2MC. See the installation instructions in [readme.md](readme.md). The native liblsl runtime for Titta.LSL is included.

## One-time publishing setup

1. Enable GitHub Actions. Protect the release tag patterns below, restrict their creation to maintainers, and protect the publishing environments with reviewers as appropriate.
2. In PyPI, configure [Trusted Publishing](https://docs.pypi.org/trusted-publishers/adding-a-publisher/) for the repository owner and repository name. Use the exact workflow filenames and GitHub environments in the table. Both wrapper projects need their own publisher entry.
3. Allow the release jobs to create GitHub Releases. Only the PyPI publishing jobs request an OIDC token. The workflows do not use a stored PyPI password. Retire the old token after verifying the new publishers.

| PyPI project | Workflow filename | Environment | Release tag pattern |
| --- | --- | --- | --- |
| TittaPy | `release-wrappers-python.yml` | `pypi-wrappers` | `wrappers-python-v*` |
| TittaLSLPy | `release-wrappers-python.yml` | `pypi-wrappers` | `wrappers-python-v*` |
| titta, after porting | `release-titta-python.yml` | `pypi-titta` | `titta-python-v*` |
| MATLAB, GitHub only | `release-matlab.yml` | none | `titta-matlab-v*` |

## Release a committed revision

Review and commit all release inputs including generated files, native builds and documentation. Push the commit normally. Fetch existing tags. The first release from this layout should include the new workflows in the tagged commit. A manual **Run workflow** builds and tests artifacts without publishing. Verify the manual run before pushing the release tag.

```sh
git fetch origin --tags
python tools/versions.py check
python tools/release.py titta-matlab
python tools/release.py wrappers-python
```

These previews do not create tags. Run only the commands for the desired releases. **Adding `--push` creates an annotated tag and starts publication.**

```sh
python tools/release.py wrappers-python --push
python tools/release.py titta-matlab --push
```

Once the main Python port exists, release it separately with `python tools/release.py titta-python --push`. Publish its required wrapper versions first. Multiple tags may point at the same commit. PyPI does not support relative links, so the workflow runs `python tools/pypi_readme.py` before building, which points those in `python/README.md` to the release tag. Do not commit the result.

For the initial versions these commands publish `wrappers-python-v2.2.0` and `titta-matlab-v3.0.0`. The MATLAB workflow attaches the ZIP and checksum and marks it as the latest GitHub Release. Python releases leave that designation alone. Use the attached ZIP for MATLAB, not GitHub's automatic source archives.

## Verify and recover

The wrapper workflow builds both packages for Windows, Linux and Intel and Apple Silicon macOS. It checks each wheel's metadata, embedded extension versions and exact dependencies, then loads an installed pair on each runner. Both wrappers must cover CPython 3.10 through 3.14 on every platform. Additional targets must also match across the two packages. TittaPy publishes first. The job waits for PyPI to expose all expected files with matching hashes before uploading TittaLSLPy.

To test a downloaded set of paired workflow artifacts in a clean Python environment, collect the wheels in one directory and run

```sh
python -m pip install packaging numpy
python -m pip install --no-index --find-links wheelhouse TittaLSLPy
python tools/verify_wheels.py wheelhouse --complete --installed
```

Omit `--complete` for one platform. Use a Python version supported by the downloaded wheels.

For a failed upload, use **Re-run failed jobs** on the original tag run while the artifacts are available. Keep the successful build jobs and their original artifacts. The uploader compares filenames and SHA-256 digests, skips matching files and stops on a conflicting digest. Do not rebuild already published files, delete a release tag, or move it to a new commit. If the original files cannot be recovered or require a code fix, issue a new version. If only GitHub Release creation failed, rerun that job. Verify the attached checksum and both PyPI project pages after publication.
