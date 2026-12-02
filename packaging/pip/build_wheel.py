"""Builds the PyPI wheel of a release: the universal binary installed as a script."""

from __future__ import annotations

import base64
import hashlib
import sys
import zipfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from release_assets import Release

PLATFORM_TAG = "py3-none-macosx_15_0_universal2"
FILE_MODE = 0o100644
EXECUTABLE_MODE = 0o100755

METADATA = """\
Metadata-Version: 2.4
Name: covane
Version: {version}
Summary: Static HTML coverage reports from llvm-cov exports
Project-URL: Repository, https://github.com/edudar/covane
License-Expression: Apache-2.0
License-File: LICENSE
Description-Content-Type: text/markdown

Covane turns the JSON from `llvm-cov export` into a static HTML coverage report and a
Markdown summary. This package carries the macOS binary (macOS 15 or later).
Documentation: https://github.com/edudar/covane
"""

WHEEL = """\
Wheel-Version: 1.0
Generator: covane packaging/pip/build_wheel.py
Root-Is-Purelib: false
Tag: {tag}
"""


def build_wheel(release: Release, folder: Path) -> Path:
    """Writes the release's wheel into folder and returns it. The same release always
    gives the same bytes, so a repeated publish uploads an identical file."""
    stem = f"covane-{release.version}"
    info = f"{stem}.dist-info"
    files = [
        (f"{stem}.data/scripts/covane", release.binary.read_bytes(), EXECUTABLE_MODE),
        (f"{info}/METADATA", METADATA.format(version=release.version).encode(), FILE_MODE),
        (f"{info}/WHEEL", WHEEL.format(tag=PLATFORM_TAG).encode(), FILE_MODE),
        (f"{info}/licenses/LICENSE", release.license.read_bytes(), FILE_MODE),
    ]
    record = f"{info}/RECORD"
    rows = [f"{name},{_digest(content)},{len(content)}" for name, content, _ in files]
    # RECORD lists itself without a digest.
    rows.append(f"{record},,")
    files.append((record, ("\n".join(rows) + "\n").encode(), FILE_MODE))
    folder.mkdir(parents=True, exist_ok=True)
    wheel = folder / f"{stem}-{PLATFORM_TAG}.whl"
    with zipfile.ZipFile(wheel, "w") as archive:
        for name, content, mode in files:
            _add(archive, name, content, mode)
    return wheel


def _digest(content: bytes) -> str:
    digest = base64.urlsafe_b64encode(hashlib.sha256(content).digest()).rstrip(b"=")
    return f"sha256={digest.decode()}"


def _add(archive: zipfile.ZipFile, name: str, content: bytes, mode: int) -> None:
    # A ZipInfo made from a name alone is dated 1980, which keeps the bytes the same.
    entry = zipfile.ZipInfo(name)
    entry.external_attr = mode << 16
    entry.compress_type = zipfile.ZIP_DEFLATED
    archive.writestr(entry, content)
