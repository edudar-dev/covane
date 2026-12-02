import contextlib
import io
import os
import unittest
from pathlib import Path

import publish

TAG = "v1.2.3"
FAILED_STATUS = 7


def channel_folder(command):
    """The folder of the publisher script a command runs."""
    return Path(next(part for part in command if "publish." in part)).parent.name


class PublishTest(unittest.TestCase):
    def setUp(self):
        self.commands = []

    def publish(self, *extra, statuses=None):
        def run(command):
            self.commands.append(command)
            return (statuses or {}).get(channel_folder(command), 0)

        output = io.StringIO()
        with contextlib.redirect_stdout(output), contextlib.redirect_stderr(output):
            try:
                status = publish.main(["--from-release", TAG, *extra], run=run)
            except SystemExit as exit:
                status = exit.code
        return status, output.getvalue()

    def channels_run(self):
        return [channel_folder(command) for command in self.commands]

    def test_runs_npm_then_pypi_then_homebrew(self):
        self.publish()
        self.assertEqual(self.channels_run(), ["npm", "pip", "homebrew"])

    def test_passes_the_release_to_each_publisher(self):
        self.publish()
        self.assertEqual([command[-2:] for command in self.commands],
                         [["--from-release", TAG]] * 3)

    def test_passes_dry_run_to_each_publisher(self):
        self.publish("--dry-run")
        self.assertEqual([command[-1] for command in self.commands], ["--dry-run"] * 3)

    def test_only_runs_the_named_channel(self):
        self.publish("--only", "pypi")
        self.assertEqual(self.channels_run(), ["pip"])

    def test_skips_each_skipped_channel(self):
        self.publish("--skip-npm", "--skip-homebrew")
        self.assertEqual(self.channels_run(), ["pip"])

    def test_refuses_to_run_with_nothing_left(self):
        status, output = self.publish("--only", "npm", "--skip-npm")
        self.assertIn("nothing left to publish", output)
        self.assertNotEqual(status, 0)

    def test_a_failure_stops_the_run_with_its_status(self):
        status, _ = self.publish(statuses={"pip": FAILED_STATUS})
        self.assertEqual((status, self.channels_run()), (FAILED_STATUS, ["npm", "pip"]))

    def test_names_the_channels_a_failure_left_unpublished(self):
        _, output = self.publish(statuses={"npm": FAILED_STATUS})
        self.assertIn("npm failed; not run: pypi, homebrew", output)

    def test_every_publisher_is_an_executable_script(self):
        scripts = [publish.PACKAGING / path for path in
                   ["npm/publish.mjs", "pip/publish.py", "homebrew/publish.py"]]
        self.assertEqual([command[-1] for command in publish.CHANNELS.values()],
                         [str(script) for script in scripts])
        self.assertTrue(all(os.access(script, os.X_OK) for script in scripts))


class RunPublisherTest(unittest.TestCase):
    def test_returns_the_publishers_exit_status(self):
        command = ["/bin/sh", "-c", f"exit {FAILED_STATUS}"]
        self.assertEqual(publish.run_publisher(command), FAILED_STATUS)


if __name__ == "__main__":
    unittest.main()
