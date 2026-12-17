import unittest

from validate_release import Refusal, check

LATEST = "v1.2.0"
OLDER = "v1.1.0"


def releases(draft=False, prerelease=False):
    def read(path):
        if path == "latest":
            return {"tag_name": LATEST}
        return {"draft": draft, "prerelease": prerelease}

    return read


class CheckTests(unittest.TestCase):
    def test_refuses_a_tag_that_is_not_a_stable_version(self):
        for tag in ("main", "v1.2", "v1.2.0-rc.1", "v1.2.0/../latest"):
            with self.subTest(tag=tag), self.assertRaises(Refusal):
                check(tag, "npm", True, True, releases())

    def test_refuses_a_draft(self):
        with self.assertRaises(Refusal):
            check(LATEST, "npm", True, True, releases(draft=True))

    def test_refuses_a_prerelease(self):
        with self.assertRaises(Refusal):
            check(LATEST, "npm", True, True, releases(prerelease=True))

    def test_refuses_publishing_to_a_disabled_channel(self):
        with self.assertRaises(Refusal):
            check(LATEST, "pypi", False, False, releases())

    def test_refuses_an_older_release_for_homebrew(self):
        with self.assertRaises(Refusal):
            check(OLDER, "homebrew", False, True, releases())

    def test_publishes_the_latest_release_to_homebrew(self):
        check(LATEST, "homebrew", False, True, releases())

    def test_publishes_an_older_release_to_npm(self):
        check(OLDER, "npm", False, True, releases())

    def test_rehearses_an_older_release_on_a_disabled_channel(self):
        check(OLDER, "homebrew", True, False, releases())


if __name__ == "__main__":
    unittest.main()
