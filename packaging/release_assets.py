"""The GitHub release is the only source for every packaging channel."""

from __future__ import annotations

import hashlib
import json
import re
import shutil
import sys
import urllib.request
import zipfile
from dataclasses import asdict, dataclass
from pathlib import Path

RELEASES_URL = "https://github.com/edudar/covane/releases/download"
TAG_PATTERN = re.compile(r"v([0-9]+\.[0-9]+\.[0-9]+)")
EXECUTABLE_MODE = 0o755


class ReleaseError(Exception):
    """A release that is missing, damaged or not shaped as package-release.sh writes it."""


@dataclass(frozen=True)
class Release:
    version: str
    sha256: str
    """Of the downloaded artifact bundle zip."""
    binary: Path
    license: Path


def version_from_tag(tag: str) -> str:
    """The version of a tag such as v0.4.0; raises ReleaseError for anything else."""
    match = TAG_PATTERN.fullmatch(tag)
    if match is None:
        raise ReleaseError(f'"{tag}" is not a release tag like v0.4.0')
    return match.group(1)


def download_release(tag: str, destination: Path, releases_url: str = RELEASES_URL) -> Release:
    """Downloads the tag's artifact bundle, checks it against its .sha256 file and unpacks
    the binary and license into destination. Nothing is unpacked unless the checksum
    matches. Raises ReleaseError otherwise."""
    version = version_from_tag(tag)
    bundle = f"covane-{version}.artifactbundle"
    destination.mkdir(parents=True, exist_ok=True)
    archive = destination / f"{bundle}.zip"
    checksum_file = destination / f"{bundle}.zip.sha256"
    for asset in (archive, checksum_file):
        _download(f"{releases_url}/{tag}/{asset.name}", asset)
    sha256 = _verified_sha256(archive, checksum_file)
    binary = destination / "covane"
    license = destination / "LICENSE"
    _unpack(archive, f"{bundle}/covane-{version}-macos/bin/covane", binary)
    _unpack(archive, f"{bundle}/LICENSE", license)
    binary.chmod(EXECUTABLE_MODE)
    return Release(version, sha256, binary, license)


def _download(url: str, target: Path) -> None:
    try:
        with urllib.request.urlopen(url) as response, target.open("wb") as file:
            shutil.copyfileobj(response, file)
    except OSError as error:
        raise ReleaseError(f"could not download {url}: {error}") from error


def _verified_sha256(archive: Path, checksum_file: Path) -> str:
    """The archive's digest, once it matches the `shasum -a 256` line for that file."""
    fields = checksum_file.read_text().split()
    if len(fields) != 2 or fields[1] != archive.name:
        raise ReleaseError(f"{checksum_file.name} does not name {archive.name}")
    sha256 = hashlib.sha256(archive.read_bytes()).hexdigest()
    if sha256 != fields[0]:
        raise ReleaseError(f"the checksum of {archive.name} does not match")
    return sha256


def _unpack(archive: Path, member: str, target: Path) -> None:
    """Writes one named member to target, so no path from the archive is ever used."""
    try:
        with zipfile.ZipFile(archive) as bundle:
            target.write_bytes(bundle.read(member))
    except KeyError as error:
        raise ReleaseError(f"{archive.name} does not hold {member}") from error
    except zipfile.BadZipFile as error:
        raise ReleaseError(f"{archive.name} is not a zip file") from error


def main(arguments: list[str]) -> int:
    """For publishers not written in Python: downloads <tag> into <folder>, from
    [releases url] if given, and prints the Release as JSON."""
    if len(arguments) not in (2, 3):
        print("usage: release_assets.py <tag> <folder> [releases url]", file=sys.stderr)
        return 64
    tag, folder, *releases_url = arguments
    try:
        release = download_release(tag, Path(folder), *releases_url)
    except ReleaseError as error:
        print(f"release assets: {error}", file=sys.stderr)
        return 1
    print(json.dumps(asdict(release), default=str))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
