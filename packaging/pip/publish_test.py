import base64
import contextlib
import csv
import hashlib
import io
import subprocess
import tempfile
import unittest
import venv
import zipfile
from pathlib import Path

import publish
from build_wheel import PLATFORM_TAG

VERSION = "1.2.3"
TAG = "v" + VERSION
BUNDLE = f"covane-{VERSION}.artifactbundle"
WHEEL = f"covane-{VERSION}-{PLATFORM_TAG}.whl"
BINARY_STATUS = 64
BINARY = f'#!/bin/sh\necho "ran with $*"\nexit {BINARY_STATUS}\n'
LICENSE = "license text\n"


class PublishTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        assets = self.root / "releases" / TAG
        assets.mkdir(parents=True)
        archive = assets / f"{BUNDLE}.zip"
        with zipfile.ZipFile(archive, "w") as zipped:
            zipped.writestr(f"{BUNDLE}/covane-{VERSION}-macos/bin/covane", BINARY)
            zipped.writestr(f"{BUNDLE}/LICENSE", LICENSE)
        digest = hashlib.sha256(archive.read_bytes()).hexdigest()
        (assets / f"{archive.name}.sha256").write_text(f"{digest}  {archive.name}\n")
        self.wheels = self.root / "wheels"
        self.uploaded = []

    def publish(self, *extra, tag=TAG, upload=None):
        output = io.StringIO()
        with contextlib.redirect_stdout(output), contextlib.redirect_stderr(output):
            status = publish.main(
                ["--from-release", tag, *extra],
                releases_url=(self.root / "releases").as_uri(),
                upload=upload or (lambda wheel: self.uploaded.append(wheel.name)))
        return status, output.getvalue()

    def build(self):
        self.assertEqual(self.publish("--build-only", str(self.wheels))[0], 0)
        return self.wheels / WHEEL

    def install(self):
        environment = self.root / "venv"
        venv.create(environment, with_pip=True)
        subprocess.run([str(environment / "bin/python"), "-m", "pip", "install", "--quiet",
                        "--no-index", "--no-cache-dir", str(self.build())],
                       check=True, capture_output=True)
        return environment / "bin"

    def test_the_installed_command_runs_the_binary(self):
        result = subprocess.run([str(self.install() / "covane"), "--title", "Kit"],
                                capture_output=True, text=True)
        self.assertEqual((result.stdout, result.returncode), ("ran with --title Kit\n", BINARY_STATUS))

    def test_the_wheel_states_its_version_and_license(self):
        with zipfile.ZipFile(self.build()) as wheel:
            metadata = wheel.read(f"covane-{VERSION}.dist-info/METADATA").decode()
            license = wheel.read(f"covane-{VERSION}.dist-info/licenses/LICENSE").decode()
        self.assertIn(f"\nVersion: {VERSION}\n", metadata)
        self.assertIn("\nLicense-Expression: Apache-2.0\n", metadata)
        self.assertEqual(license, LICENSE)

    def test_the_record_lists_every_file_with_its_digest(self):
        record = f"covane-{VERSION}.dist-info/RECORD"
        with zipfile.ZipFile(self.build()) as wheel:
            rows = {row[0]: row[1:] for row in csv.reader(wheel.read(record).decode().splitlines())}
            self.assertEqual(set(rows), set(wheel.namelist()))
            for name in set(rows) - {record}:
                content = wheel.read(name)
                digest = base64.urlsafe_b64encode(hashlib.sha256(content).digest()).rstrip(b"=")
                self.assertEqual(rows[name], [f"sha256={digest.decode()}", str(len(content))])

    def test_the_same_release_builds_the_same_bytes(self):
        first = self.build().read_bytes()
        self.assertEqual(self.build().read_bytes(), first)

    def test_publishing_uploads_the_wheel(self):
        status, _ = self.publish()
        self.assertEqual((status, self.uploaded), (0, [WHEEL]))

    def test_build_only_uploads_nothing(self):
        self.build()
        self.assertEqual(self.uploaded, [])

    def test_dry_run_names_the_wheel_and_uploads_nothing(self):
        status, output = self.publish("--dry-run")
        self.assertIn(WHEEL, output)
        self.assertEqual((status, self.uploaded), (0, []))

    def test_a_missing_release_uploads_nothing(self):
        status, output = self.publish(tag="v9.9.9")
        self.assertIn("could not download", output)
        self.assertEqual((status, self.uploaded), (1, []))

    def test_reports_a_failed_upload(self):
        def refuse(wheel):
            raise subprocess.CalledProcessError(1, ["twine", "upload"])

        status, output = self.publish(upload=refuse)
        self.assertEqual(status, 1)
        self.assertIn("twine upload", output)

    def test_reports_a_missing_twine(self):
        def absent(wheel):
            raise FileNotFoundError(2, "No such file or directory", "twine")

        status, output = self.publish(upload=absent)
        self.assertEqual(status, 1)
        self.assertIn("twine", output)


if __name__ == "__main__":
    unittest.main()
