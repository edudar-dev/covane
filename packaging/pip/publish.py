#!/usr/bin/env python3
"""Publishes a release to PyPI:

    packaging/pip/publish.py --from-release v0.4.0 [--dry-run | --build-only <folder>]

Uploads with `twine` and its usual credentials. --build-only writes the wheel and
uploads nothing, for CI's trusted publishing.
"""

from __future__ import annotations

import argparse
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Callable

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from build_wheel import build_wheel
from release_assets import RELEASES_URL, ReleaseError, download_release

Upload = Callable[[Path], None]


def twine_upload(wheel: Path) -> None:
    """Uploads the wheel with the `twine` on PATH."""
    subprocess.run(["twine", "upload", str(wheel)], check=True)


def main(arguments: list[str], releases_url: str = RELEASES_URL,
         upload: Upload = twine_upload) -> int:
    """Exit status 0 on success, 1 when the release or the upload failed."""
    parser = argparse.ArgumentParser(description="Publish a release to PyPI.")
    parser.add_argument("--from-release", required=True, metavar="TAG")
    action = parser.add_mutually_exclusive_group()
    action.add_argument("--dry-run", action="store_true", help="build, then discard")
    action.add_argument("--build-only", metavar="FOLDER", type=Path,
                        help="write the wheel there and upload nothing")
    options = parser.parse_args(arguments)
    try:
        with tempfile.TemporaryDirectory() as folder:
            work = Path(folder)
            release = download_release(options.from_release, work / "release", releases_url)
            wheel = build_wheel(release, options.build_only or work / "wheels")
            if options.build_only:
                print(f"Built {wheel}")
            elif options.dry_run:
                print(f"Dry run: built {wheel.name}, uploaded nothing")
            else:
                upload(wheel)
                print(f"Published {wheel.name}")
    except ReleaseError as error:
        print(f"pypi publish: {error}", file=sys.stderr)
        return 1
    except subprocess.CalledProcessError as error:
        print(f"pypi publish: {' '.join(error.cmd)} failed", file=sys.stderr)
        return 1
    except FileNotFoundError as error:
        print(f"pypi publish: {error.filename} was not found", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
