"""Build the MATLAB runtime archive from an explicit subset of the checkout."""
import argparse
import hashlib
from pathlib import Path
import subprocess
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

from versions import ROOT, read, sync, versions

FILES = {"LICENSE", "readme.md", "HDF5_FORMAT.md", "addTittaToPath.m", "wrappers/LSL/README.md",
         "demo_analysis/function_library/I2MC/get_I2MC.txt"}
FOLDERS = {"@Titta", "+Titta", "@TalkToProLab", "+TalkToProLab", "demo_experiments", "demo_analysis"}
EXCLUDE = {"MatlabWebSocket", "liblsl_Matlab", "I2MC", "data", "results", "stimuli", "+mex"}
EMPTY = ("demo_analysis/data/mat", "demo_analysis/results/AOImasks", "demo_analysis/stimuli")


def runtime(native):
    # Archive aliases as regular files, also on Windows checkouts without symlinks.
    files = {f"{stem}_v{major}.{ext}" for stem in ("sdk", "lsl_sdk")
             for major in (1, 2) for ext in ("mexw64", "mexa64")}
    files.update(["tobii_research_v1.dll", "tobii_research_v2.dll", "lsl.dll"])
    aliases = {}
    for key, name, abi in (("tobii_v1", "libtobii_research", "1"),
                           ("tobii_v2", "libtobii_research", "2"), ("liblsl", "liblsl", "2")):
        version = ".".join(native[key].split(".")[:3])
        so, dylib = f"{name}.so.{version}", f"{name}.{version}.dylib"
        files.update([so, dylib])
        aliases[f"{name}.so.{abi}"] = so
        aliases[f"{name}.{abi}.dylib"] = dylib
        if abi == "2":
            aliases[f"{name}.so"] = so
            aliases[f"{name}.dylib"] = dylib
        if key == "liblsl":
            aliases["lsl.framework/Versions/A/lsl"] = dylib
    return {**{f: f for f in files}, **aliases}


def inventory(data):
    v = versions(data)
    labels = {"Titta MATLAB": v["titta-matlab"], "MATLAB SDK wrapper": v["sdk-matlab"],
              "MATLAB LSL wrapper": v["lsl-matlab"], "Tobii Pro SDK v1": data["native"]["tobii_v1"],
              "Tobii Pro SDK v2": data["native"]["tobii_v2"], "liblsl": data["native"]["liblsl"]}
    return "".join(f"{key:24}{value}\n" for key, value in labels.items())


def check_mex(path, data):
    # Preflight for hosts that cannot load the other platform's MEX.
    # The release workflow also invokes the version queries on each OS.
    lsl = path.name.startswith("lsl_")
    expected = versions(data)["lsl-matlab" if lsl else "sdk-matlab"]
    api = b"GetLSLVersion" if lsl else b"isLogging"
    binary = path.read_bytes()
    if (b"getWrapperVersion" not in binary or api not in binary
            or b"\0" + expected.encode() + b"\0" not in binary):
        raise ValueError(f"Rebuild {path.name} with the current API and wrapper version {expected}")


def sources(data, preview):
    cmd = ["git", "ls-files", "-z", "--cached"]
    if preview:
        cmd.extend(["--others", "--exclude-standard"])
    names = set(subprocess.check_output(cmd, cwd=ROOT).decode().split("\0"))
    selected = {}
    for name in names:
        p = Path(name)
        if name not in FILES:
            if not any(name.startswith(d + "/") for d in FOLDERS):
                continue
            if EXCLUDE.intersection(p.parts):
                continue
            if p.suffix not in {".m", ".md", ".gif", ".png", ".jpg", ".jpeg"}:
                continue
        if (ROOT / p).is_file():
            selected[name] = ROOT / p
    # Git lists the submodule as one entry. Include only its runtime and license.
    websocket = Path("+TalkToProLab/MatlabWebSocket")
    jars = list((ROOT / websocket / "jar").glob("matlab-websocket-*.jar"))
    if len(jars) != 1:
        raise ValueError(f"Expected one MatlabWebSocket JAR. Run git submodule update --init -- {websocket.as_posix()}")
    for path in [websocket / "LICENSE", websocket / "src/WebSocketClient.m",
                 websocket / "src/WebSocketConnection.m", websocket / "src/WebSocketServer.m",
                 jars[0].relative_to(ROOT)]:
        if not (ROOT / path).is_file():
            raise ValueError(f"Missing MatlabWebSocket file: {path}")
        selected[path.as_posix()] = ROOT / path
    stale = []
    for name, target in sorted(runtime(data["native"]).items()):
        src = "+Titta/+mex/" + target
        if src not in names or not (ROOT / src).is_file():
            raise ValueError(f"Missing release binary: {src}")
        if name.endswith((".mexw64", ".mexa64")):
            try:
                check_mex(ROOT / src, data)
            except ValueError as exc:
                stale.append(str(exc))
        if name == target and (name == "lsl.dll" or name.startswith("liblsl.")):
            tag = f"refs/tags/v{data['native']['liblsl']}/".encode()
            if tag not in (ROOT / src).read_bytes():
                raise ValueError(f"{name} does not contain the expected liblsl release tag")
        selected["+Titta/+mex/" + name] = ROOT / src
    if stale:
        raise ValueError("\n".join(stale))
    required = FILES | {"+Titta/DummyMode.m", "+Titta/+ui/ETHead.m",
                        "@Titta/Titta.m", "@Titta/getVersion.m", "+Titta/+SDK/getVersion.m",
                        "+Titta/+LSL/getVersion.m", "+Titta/+SDK/EyeTracker.m",
                        "+Titta/+LSL/Sender.m", "+Titta/+LSL/Receiver.m",
                        "+Titta/+detail/getMexFunction.m", "@TalkToProLab/TalkToProLab.m",
                        "@TalkToProLab/private/stimulusGaps.m", "+TalkToProLab/DummyMode.m",
                        "+TalkToProLab/+detail/SimpleWSClient.m",
                        "demo_experiments/LSL/readme.m", "demo_experiments/LSL/readme_master.m",
                        "demo_experiments/LSL/wally_face.jpg", "demo_experiments/LSL/wally_search.png",
                        "demo_analysis/LSL/showGaze.m",
                        "demo_experiments/assets/colorWheel.gif", "demo_experiments/assets/flower.gif",
                        "demo_experiments/assets/im1.jpeg", "demo_experiments/assets/im2.jpeg",
                        "demo_experiments/assets/im3.jpeg"}
    missing = required - selected.keys()
    if missing:
        raise ValueError(f"Missing MATLAB files: {sorted(missing)}")
    return selected


def package(out, preview=False):
    data = read()
    sync(data)
    files = sources(data, preview)
    out.mkdir(parents=True, exist_ok=True)
    path = out / f"Titta-MATLAB-{versions(data)['titta-matlab']}.zip"
    with ZipFile(path, "w") as archive:
        def add(name, content):
            entry = ZipInfo("Titta/" + name)
            entry.create_system = 3
            entry.external_attr = (0o40755 << 16 | 16) if name.endswith("/") else 0o100644 << 16
            archive.writestr(entry, content, compress_type=ZIP_DEFLATED)

        add("VERSION.txt", inventory(data))
        for folder in EMPTY:
            add(folder + "/", b"")
        for name, src in sorted(files.items()):
            add(name, src.read_bytes())
    with ZipFile(path) as archive:
        bad = archive.testzip()
        if bad:
            raise ValueError(f"Corrupt ZIP member: {bad}")
    with path.open("rb") as stream:
        digest = hashlib.file_digest(stream, "sha256").hexdigest()
    path.with_suffix(".zip.sha256").write_text(f"{digest}  {path.name}\n", encoding="ascii", newline="\n")
    print(f"{path} ({len(files)} files plus VERSION.txt)")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, default=ROOT / "dist")
    parser.add_argument("--include-untracked", action="store_true", help="Local previews only")
    args = parser.parse_args()
    package(args.out, args.include_untracked)
