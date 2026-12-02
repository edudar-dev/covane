import hashlib
import os
import tempfile
import unittest
import zipfile
from pathlib import Path

from release_assets import ReleaseError, download_release, version_from_tag

VERSION = "1.2.3"
TAG = "v" + VERSION
BUNDLE = f"covane-{VERSION}.artifactbundle"
ARCHIVE = BUNDLE + ".zip"
BINARY_MEMBER = f"{BUNDLE}/covane-{VERSION}-macos/bin/covane"
LICENSE_MEMBER = f"{BUNDLE}/LICENSE"
BINARY = b"#!/bin/sh\necho covane\n"
LICENSE = b"license text\n"


class VersionFromTagTest(unittest.TestCase):
    def test_drops_the_v(self):
        self.assertEqual(version_from_tag("v0.4.0"), "0.4.0")

    def test_refuses_what_is_not_a_release_tag(self):
        for tag in ["0.4.0", "v0.4", "main", "v0.4.0/../x"]:
            with self.subTest(tag=tag), self.assertRaises(ReleaseError):
                version_from_tag(tag)


class DownloadReleaseTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        root = Path(folder.name)
        self.assets = root / "releases" / TAG
        self.assets.mkdir(parents=True)
        self.releases_url = (root / "releases").as_uri()
        self.destination = root / "unpacked"

    def publish(self, members=None, digest=None, named=ARCHIVE):
        members = members or {BINARY_MEMBER: BINARY, LICENSE_MEMBER: LICENSE}
        with zipfile.ZipFile(self.assets / ARCHIVE, "w") as archive:
            for name, content in members.items():
                archive.writestr(name, content)
        digest = digest or hashlib.sha256((self.assets / ARCHIVE).read_bytes()).hexdigest()
        (self.assets / (ARCHIVE + ".sha256")).write_text(f"{digest}  {named}\n")
        return digest

    def download(self):
        return download_release(TAG, self.destination, self.releases_url)

    def test_unpacks_the_binary_as_executable(self):
        self.publish()
        binary = self.download().binary
        self.assertEqual(binary.read_bytes(), BINARY)
        self.assertTrue(os.access(binary, os.X_OK))

    def test_unpacks_the_license(self):
        self.publish()
        self.assertEqual(self.download().license.read_bytes(), LICENSE)

    def test_reports_the_version_and_archive_checksum(self):
        digest = self.publish()
        release = self.download()
        self.assertEqual((release.version, release.sha256), (VERSION, digest))

    def test_refuses_a_checksum_mismatch_and_unpacks_nothing(self):
        self.publish(digest="0" * 64)
        with self.assertRaisesRegex(ReleaseError, "checksum"):
            self.download()
        self.assertEqual(list(self.destination.rglob("covane")), [])

    def test_refuses_a_checksum_of_another_file(self):
        self.publish(named="other.zip")
        with self.assertRaisesRegex(ReleaseError, "does not name"):
            self.download()

    def test_names_a_missing_asset(self):
        with self.assertRaisesRegex(ReleaseError, ARCHIVE):
            self.download()

    def test_names_a_file_the_bundle_lacks(self):
        self.publish(members={LICENSE_MEMBER: LICENSE})
        with self.assertRaisesRegex(ReleaseError, "bin/covane"):
            self.download()


if __name__ == "__main__":
    unittest.main()
