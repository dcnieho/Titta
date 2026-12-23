"""Validate and preview one release. Only --push creates and pushes a tag."""
import argparse
import subprocess
from versions import ROOT, RELEASES, read, sync, versions, check_base


def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT, text=True).strip()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("target", choices=RELEASES)
    parser.add_argument("--push", action="store_true")
    args = parser.parse_args()
    data = read()
    sync(data)
    if args.target == "titta-python" and not (ROOT / "python/pyproject.toml").is_file():
        parser.error("The main Python port is not in this checkout yet.")
    if args.target == "titta-matlab":
        from package_matlab import sources
        try:
            sources(data, preview=False)
        except ValueError as exc:
            parser.error(str(exc))
    tag = f"{args.target}-v{versions(data)[args.target]}"
    print(f"{tag} at {git('rev-parse', 'HEAD')}")
    if not args.push:
        print("Preview only. Commit release files and use --push to publish.")
        return
    if git("status", "--porcelain", "--untracked-files=no"):
        parser.error("Commit tracked changes before releasing.")
    demos = ["demo_experiments", "demo_analysis"] if args.target == "titta-matlab" else []
    if git("ls-files", "--others", "--exclude-standard", "--", "tools", "+Titta", "@Titta",
           "+TalkToProLab", "@TalkToProLab",
           "versions.toml", ".github", "python", "wrappers", *demos):
        parser.error("Untracked release inputs found. Check git status.")
    previous = git("tag", "--list", f"{args.target}-v*", "--sort=-version:refname").splitlines()
    if previous:
        check_base(data, previous[0])
    if git("ls-remote", "--tags", "origin", f"refs/tags/{tag}"):
        parser.error("Already published or pending. Resume the existing workflow run.")
    if tag in previous:
        if git("rev-list", "-n1", tag) != git("rev-parse", "HEAD"):
            parser.error("Local tag points to another commit.")
    else:
        git("tag", "-a", tag, "-m", tag)
    git("push", "origin", f"refs/tags/{tag}")


if __name__ == "__main__":
    main()
