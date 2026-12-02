#!/usr/bin/env python3
"""Writes a release's formula to the Homebrew tap:

    packaging/homebrew/publish.py --from-release v0.4.0 [--dry-run]

Pushes with HOMEBREW_TAP_TOKEN when it is set, otherwise with your own `gh` sign-in.
"""

from __future__ import annotations

import argparse
import base64
import os
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Callable

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from release_assets import RELEASES_URL, Release, ReleaseError, download_release

TAP = "edudar/homebrew-covane"
FORMULA = "Formula/covane.rb"
TEMPLATE = Path(__file__).resolve().parent / FORMULA
COMMITTER = ["-c", "user.name=github-actions[bot]",
             "-c", "user.email=41898282+github-actions[bot]@users.noreply.github.com"]

Clone = Callable[[Path], None]


def render_formula(release: Release) -> str:
    """The tap's formula for the release, filled in from the template beside this file."""
    url = f"{RELEASES_URL}/v{release.version}/covane-{release.version}.artifactbundle.zip"
    return TEMPLATE.read_text().replace("@URL@", url).replace("@SHA256@", release.sha256)


def clone_tap(destination: Path) -> None:
    """Clones the tap into destination, with HOMEBREW_TAP_TOKEN when set and the `gh`
    sign-in otherwise."""
    if os.environ.get("HOMEBREW_TAP_TOKEN"):
        _run(["git", "clone", f"https://github.com/{TAP}.git", str(destination)])
    else:
        _run(["gh", "repo", "clone", TAP, str(destination)])


def main(arguments: list[str], releases_url: str = RELEASES_URL, clone: Clone = clone_tap) -> int:
    """Exit status 0 when the tap holds the release's formula, 1 when it could not be
    published."""
    parser = argparse.ArgumentParser(description="Write a release's formula to the tap.")
    parser.add_argument("--from-release", required=True, metavar="TAG")
    parser.add_argument("--dry-run", action="store_true", help="print the formula only")
    options = parser.parse_args(arguments)
    try:
        with tempfile.TemporaryDirectory() as folder:
            work = Path(folder)
            release = download_release(options.from_release, work / "release", releases_url)
            formula = render_formula(release)
            if options.dry_run:
                print(formula, end="")
                return 0
            clone(work / "tap")
            if _push_formula(work / "tap", formula, release.version):
                print(f"Published Covane {release.version} to {TAP}")
            else:
                print(f"Nothing changed: {TAP} already has this formula")
    except ReleaseError as error:
        print(f"homebrew publish: {error}", file=sys.stderr)
        return 1
    except subprocess.CalledProcessError as error:
        command = " ".join(error.cmd)
        print(f"homebrew publish: {command} failed:\n{error.stderr}", file=sys.stderr)
        return 1
    return 0


def _push_formula(tap: Path, formula: str, version: str) -> bool:
    """Commits and pushes the formula; False when the tap already holds it."""
    target = tap / FORMULA
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(formula)
    git = ["git", "-C", str(tap)]
    _run([*git, "add", FORMULA])
    if not _run([*git, "status", "--porcelain", "--", FORMULA]).stdout:
        return False
    _run([*git, *COMMITTER, "commit", "--quiet", "-m", f"covane {version}"])
    _run([*git, "push", "--quiet", "origin", "HEAD"])
    return True


def _run(command: list[str]) -> subprocess.CompletedProcess:
    return subprocess.run(command, check=True, capture_output=True, text=True,
                          env=_tap_environment())


def _tap_environment() -> dict[str, str]:
    """The environment for git and gh. With a token, git reads it from here as a request
    header, so it never reaches a command line, a file or the remote's address."""
    token = os.environ.get("HOMEBREW_TAP_TOKEN")
    if not token:
        return dict(os.environ)
    credentials = base64.b64encode(f"x-access-token:{token}".encode()).decode()
    return {
        **os.environ,
        "GIT_CONFIG_COUNT": "1",
        "GIT_CONFIG_KEY_0": "http.https://github.com/.extraheader",
        "GIT_CONFIG_VALUE_0": f"AUTHORIZATION: basic {credentials}",
    }


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
