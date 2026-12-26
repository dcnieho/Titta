"""Offline release checks. No pushes, tags, hardware, or PyPI access."""
from copy import deepcopy
import hashlib
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import package_matlab
import pypi_files
import pypi_readme
import versions


class Releases(unittest.TestCase):
    def setUp(self):
        self.data = versions.read()

    def test_mex_preflight(self):
        for stem, family, api in (("sdk", "sdk-matlab", b"isLogging"),
                                  ("lsl_sdk", "lsl-matlab", b"GetLSLVersion")):
            expected = versions.versions(self.data)[family].encode()
            with tempfile.TemporaryDirectory() as temp:
                for extension in ("mexw64", "mexa64"):
                    path = Path(temp) / f"{stem}_v2.{extension}"
                    header = b"getWrapperVersion\0" + api + b"\0"
                    for stale in (header + b"0.0.0\0", b"\0" + expected + b"\0"):
                        path.write_bytes(stale)
                        with self.assertRaises(ValueError):
                            package_matlab.check_mex(path, self.data)
                    path.write_bytes(header + expected + b"\0")
                    package_matlab.check_mex(path, self.data)

    def test_matlab_patch(self):
        for target in ("sdk-matlab", "lsl-matlab"):
            after = deepcopy(self.data)
            versions.bump(after, target, "patch")
            versions.validate_change(self.data, after)
            expected = versions.numbers(self.data)
            for key in (target, "titta-matlab"):
                major, minor, n = expected[key]
                expected[key] = major, minor, n + 1
            self.assertEqual(expected, versions.numbers(after))
            after["titta"] = self.data["titta"]
            with self.assertRaises(ValueError):
                versions.validate_change(self.data, after)

    def test_minor_reset(self):
        versions.bump(self.data, "wrappers-python", "patch")
        versions.bump(self.data, "sdk-matlab", "patch")
        before = versions.numbers(self.data)
        versions.bump(self.data, "wrappers", "minor")
        after = versions.numbers(self.data)
        self.assertEqual(after["titta-python"], before["titta-python"])
        self.assertEqual(after["titta-matlab"][2], before["titta-matlab"][2] + 1)
        for key in ("sdk-matlab", "lsl-matlab", "wrappers-python"):
            major, minor, _ = before[key]
            self.assertEqual(after[key], (major, minor + 1, 0))

    def test_sync_and_cli(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            manifest = root / "versions.toml"
            for path in [versions.MANIFEST, *(p for p, _ in versions.generated(self.data))]:
                dest = root / path.relative_to(versions.ROOT)
                dest.parent.mkdir(parents=True, exist_ok=True)
                dest.write_bytes(path.read_bytes())
            with patch.object(versions, "ROOT", root), patch.object(versions, "MANIFEST", manifest):
                for target, level in (("wrappers-python", "patch"), ("lsl-matlab", "patch"),
                                      ("wrappers", "minor"), ("titta", "major")):
                    versions.bump(self.data, target, level)
                    with patch("sys.argv", ["versions.py", "bump", target, level]), patch("builtins.print"):
                        versions.main()
                    self.assertEqual(self.data, versions.read())
                    versions.sync(self.data)
                (root / "@Titta/getVersion.m").write_text("stale")
                with self.assertRaises(ValueError):
                    versions.sync(self.data)

    def test_resume_hashes(self):
        with tempfile.TemporaryDirectory() as temp:
            wheel = Path(temp) / "example.whl"
            wheel.write_bytes(b"wheel")
            self.assertEqual([wheel], pypi_files.missing([wheel], {}))
            self.assertFalse(pypi_files.missing([wheel], {wheel.name: hashlib.sha256(b"wheel").hexdigest()}))
            with self.assertRaises(ValueError):
                pypi_files.missing([wheel], {wheel.name: "different"})

    def test_pypi_readme(self):
        folder = versions.ROOT / "python"

        def convert(text):
            return pypi_readme.absolute(text, folder, "v1")

        url = pypi_readme.URL
        self.assertEqual(f"[a]({url}/tree/v1/python/demos), [b]({url}/blob/v1/readme.md#usage)",
                         convert("[a](demos), [b](../readme.md#usage)"))
        for same in ("[a](https://example.com/b)", "[a](#usage)", "`x[0](y)`", "```python\nx[0](y)\n```"):
            self.assertEqual(same, convert(same))
        with self.assertRaises(ValueError):
            convert("[a](missing.md)")
        # Those of the readme itself all exist
        convert((folder / "README.md").read_text(encoding="utf-8"))


if __name__ == "__main__":
    unittest.main()
