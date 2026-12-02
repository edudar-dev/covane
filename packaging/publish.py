#!/usr/bin/env python3
"""Publishes a release to every channel, in order: npm, PyPI, Homebrew.

    packaging/publish.py --from-release v0.4.0 [--only <channel>] [--skip-npm]
        [--skip-pypi] [--skip-homebrew] [--dry-run]

The first channel that fails stops the run.
"""

from __future__ import annotations

import argparse
import subprocess
import sys
from pathlib import Path
from typing import Callable

PACKAGING = Path(__file__).resolve().parent
# In publishing order; each publisher takes --from-release and --dry-run.
CHANNELS = {
    "npm": ["node", str(PACKAGING / "npm/publish.mjs")],
    "pypi": [sys.executable, str(PACKAGING / "pip/publish.py")],
    "homebrew": [sys.executable, str(PACKAGING / "homebrew/publish.py")],
}
NOT_FOUND_STATUS = 127

Run = Callable[[list], int]


def run_publisher(command: list) -> int:
    """Runs one channel's publisher, showing its output; returns its exit status."""
    try:
        return subprocess.run(command).returncode
    except FileNotFoundError as error:
        print(f"publish: {error.filename} was not found", file=sys.stderr)
        return NOT_FOUND_STATUS


def main(arguments: list[str], run: Run = run_publisher) -> int:
    """Exit status 0 when every chosen channel succeeded, otherwise the failed one's."""
    parser = argparse.ArgumentParser(description="Publish a release to every channel.")
    parser.add_argument("--from-release", required=True, metavar="TAG")
    parser.add_argument("--only", choices=CHANNELS, help="publish this channel alone")
    for channel in CHANNELS:
        parser.add_argument(f"--skip-{channel}", action="store_true")
    parser.add_argument("--dry-run", action="store_true", help="publish nothing")
    options = parser.parse_args(arguments)
    chosen = [channel for channel in CHANNELS
              if options.only in (None, channel) and not getattr(options, f"skip_{channel}")]
    if not chosen:
        parser.error("nothing left to publish")
    extra = ["--from-release", options.from_release, *(["--dry-run"] if options.dry_run else [])]
    for position, channel in enumerate(chosen):
        # Flushed so the heading stays above what the publisher prints.
        print(f"== {channel}", flush=True)
        status = run([*CHANNELS[channel], *extra])
        if status != 0:
            remaining = ", ".join(chosen[position + 1:]) or "none"
            print(f"publish: {channel} failed; not run: {remaining}", file=sys.stderr)
            return status
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
