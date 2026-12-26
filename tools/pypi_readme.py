"""Make the relative links in the readme of titta absolute, as PyPI only supports those.

They point to the files at the release tag. Run this in a temporary checkout, just before building.
"""
from pathlib import Path
import re

from versions import ROOT, read, versions

URL = "https://github.com/dcnieho/Titta"
# Code is matched first, so that it is skipped
LINK = re.compile(r"^```.*?^```|`[^`\n]*`|(?<=\]\()(?P<target>[^)\s]+)(?=\))", re.MULTILINE | re.DOTALL)


def absolute(text, folder, tag):
    def replace(match):
        target = match["target"]
        if target is None or re.match(r"#|[a-z]+:", target):
            return match[0]
        name, hash_, anchor = target.partition("#")
        path = (folder / name).resolve()
        if not path.exists():
            raise ValueError(f"The readme links to a file that does not exist: {target}")
        kind = "tree" if path.is_dir() else "blob"
        return f"{URL}/{kind}/{tag}/{path.relative_to(ROOT.resolve()).as_posix()}{hash_}{anchor}"
    return LINK.sub(replace, text)


def main():
    path = ROOT / "python" / "README.md"
    tag = f"titta-python-v{versions(read())['titta-python']}"
    path.write_text(absolute(path.read_text(encoding="utf-8"), path.parent, tag), encoding="utf-8")


if __name__ == "__main__":
    main()
