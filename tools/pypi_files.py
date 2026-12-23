"""Prepare only missing PyPI files, or wait for all original hashes to be visible."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import time
from urllib.error import HTTPError
from urllib.request import urlopen

from versions import read, versions


def published(package, version):
    try:
        with urlopen(f"https://pypi.org/pypi/{package}/{version}/json", timeout=30) as response:
            files = json.load(response)["urls"]
    except HTTPError as error:
        if error.code == 404:
            return {}
        raise
    return {f["filename"]: f["digests"]["sha256"] for f in files}


def missing(files, remote):
    remaining = []
    for path in files:
        if path.name not in remote:
            remaining.append(path)
        else:
            with path.open("rb") as stream:
                checksum = hashlib.file_digest(stream, "sha256").hexdigest()
            if remote[path.name] != checksum:
                raise ValueError(f"Different file already published: {path.name}. Use the original build.")
    return remaining


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("package", choices=["titta", "tittapy", "tittalslpy"])
    parser.add_argument("--wait", action="store_true")
    args = parser.parse_args()
    version = versions(read())["titta-python" if args.package == "titta" else "wrappers-python"]
    files = list(Path("dist").glob(f"{args.package}-{version}-*.whl"))
    if not files:
        raise ValueError(f"No {args.package} wheels for {version}")
    if args.package == "titta":
        files.append(Path(f"dist/titta-{version}.tar.gz"))
    for _ in range(30 if args.wait else 1):
        remaining = missing(files, published(args.package, version))
        if not remaining:
            return
        if not args.wait:
            folder = Path("pending") / args.package
            folder.mkdir(parents=True)
            for path in remaining:
                shutil.copyfile(path, folder / path.name)
            return
        time.sleep(10)
    raise RuntimeError(f"Timed out waiting for {remaining}")


if __name__ == "__main__":
    main()
