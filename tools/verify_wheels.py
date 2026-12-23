"""Verify wheel metadata and platform pairs before uploading either project."""
import argparse
from email.parser import BytesParser
import importlib
from importlib.metadata import version
from pathlib import Path
import platform
from zipfile import ZipFile

from packaging.requirements import Requirement
from packaging.utils import canonicalize_name, parse_wheel_filename

from versions import read, versions


def inspect_wheels(folder, complete):
    expected = versions(read())["wrappers-python"]
    targets = {"tittapy": set(), "tittalslpy": set()}
    for path in folder.glob("*.whl"):
        name, number, _, tags = parse_wheel_filename(path.name)
        if name not in targets or str(number) != expected:
            raise ValueError(f"Unexpected filename: {path}")
        with ZipFile(path) as wheel:
            meta, = [n for n in wheel.namelist() if n.endswith(".dist-info/METADATA")]
            info = BytesParser().parsebytes(wheel.read(meta))
        if canonicalize_name(info["Name"]) != name or info["Version"] != expected:
            raise ValueError(f"Incorrect metadata: {path}")
        if name == "tittalslpy":
            deps = [Requirement(r) for r in info.get_all("Requires-Dist", [])]
            sdk = [d for d in deps if canonicalize_name(d.name) == "tittapy"]
            if len(sdk) != 1 or str(sdk[0].specifier) != "==" + expected or sdk[0].marker:
                raise ValueError(f"{path} must require TittaPy=={expected}")
        if targets[name].intersection(tags):
            raise ValueError(f"Duplicate wheel target: {path}")
        targets[name].update(tags)
    tags = targets["tittapy"]
    if not tags or tags != targets["tittalslpy"]:
        raise ValueError(f"Missing wheel pairs: {tags ^ targets['tittalslpy']}")
    if complete:
        for prefix, arch in (("win", "amd64"), ("manylinux", "x86_64"),
                             ("macosx", "x86_64"), ("macosx", "arm64")):
            if not any(t.platform.startswith(prefix) and t.platform.endswith(arch) for t in tags):
                raise ValueError(f"No {prefix} {arch} wheels")
    print(f"Matched {len(tags)} wrapper targets for {expected}")


def test_installed():
    data = read()
    expected = versions(data)["wrappers-python"]
    arm_mac = platform.system() == "Darwin" and platform.machine() == "arm64"
    for major in ([2] if arm_mac else [1, 2]):
        for pkg in ("TittaPy", "TittaLSLPy"):
            module = importlib.import_module(f"{pkg}_v{major}")
            if version(pkg) != expected or module.__version__ != expected:
                raise ValueError(f"{pkg} metadata or extension version differs from {expected}")
            actual = (module.get_SDK_version() if pkg == "TittaPy"
                      else module.get_Tobii_SDK_version())
            if actual != data["native"][f"tobii_v{major}"]:
                raise ValueError(f"Unexpected Tobii SDK version: {actual}")
        major_lsl, minor, _ = map(int, data["native"]["liblsl"].split("."))
        if module.get_LSL_version() != 100 * major_lsl + minor:
            raise ValueError("Unexpected liblsl version")
    print("Installed extensions passed")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--complete", action="store_true")
    parser.add_argument("--installed", action="store_true")
    args = parser.parse_args()
    inspect_wheels(args.folder, args.complete)
    if args.installed:
        test_installed()
