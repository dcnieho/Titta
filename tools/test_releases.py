"""Offline release checks. No pushes, tags, hardware, or PyPI access."""
from copy import deepcopy
import hashlib
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import pypi_files
import versions


class Releases(unittest.TestCase):
    def setUp(self):
        self.data = versions.read()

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


if __name__ == "__main__":
    unittest.main()
