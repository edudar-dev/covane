#!/usr/bin/env python3
"""Unit tests for Covane documentation and archive-freeze guardrails."""
from __future__ import annotations

import importlib.util
import os
import pathlib
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

_SPEC = importlib.util.spec_from_file_location("check_docs", pathlib.Path(__file__).with_name("check-docs.py"))
assert _SPEC is not None and _SPEC.loader is not None
check_docs = importlib.util.module_from_spec(_SPEC)
_SPEC.loader.exec_module(check_docs)


class CheckDocsTests(unittest.TestCase):
    def setUp(self) -> None:
        self.tempdir = tempfile.TemporaryDirectory()
        self.addCleanup(self.tempdir.cleanup)
        self.root = pathlib.Path(self.tempdir.name)
        (self.root / "docs" / "spec").mkdir(parents=True)
        (self.root / "docs" / "archive" / "plans").mkdir(parents=True)
        (self.root / "AGENTS.md").write_text(
            "# Working\n\nSee [README](README.md) and [Dist](docs/DISTRIBUTION.md#releases).\n",
            encoding="utf-8",
        )
        (self.root / "README.md").write_text("# Covane\n\nSee [Spec](docs/spec/README.md).\n", encoding="utf-8")
        (self.root / "docs" / "DISTRIBUTION.md").write_text("# Distribution\n\n## Releases\n", encoding="utf-8")
        (self.root / "docs" / "spec" / "README.md").write_text(
            "# Spec\n\nSee [Archive](../archive/README.md) and [Decisions](../DECISIONS.md).\n",
            encoding="utf-8",
        )
        (self.root / "docs" / "DECISIONS.md").write_text(
            "# Decisions\n\n| ID | Decision | Status |\n|---|---|---|\n| D1 | Core | Active |\n",
            encoding="utf-8",
        )
        (self.root / "docs" / "archive" / "README.md").write_text(
            "# Archive\n\nLegacy `docs/DESIGN.md` lookup.\n",
            encoding="utf-8",
        )

    def _git(self, *args: str) -> str:
        env = dict(
            os.environ,
            GIT_CONFIG_GLOBAL=os.devnull,
            GIT_CONFIG_NOSYSTEM="1",
            GIT_AUTHOR_NAME="Test",
            GIT_AUTHOR_EMAIL="test@example.invalid",
            GIT_COMMITTER_NAME="Test",
            GIT_COMMITTER_EMAIL="test@example.invalid",
        )
        return subprocess.check_output(
            ["git", "-C", str(self.root), *args],
            env=env,
            stderr=subprocess.STDOUT,
        ).decode().strip()

    def _init_git_repo(self) -> str:
        self._git("init", "-q", "-b", "main")
        self._git("add", ".")
        self._git("commit", "-q", "-m", "initial")
        return self._git("rev-parse", "HEAD")

    def test_valid_baseline_passes(self) -> None:
        self.assertEqual(check_docs.run_checks(self.root), [])

    def test_broken_relative_link_and_root_escape_fail(self) -> None:
        (self.root / "README.md").write_text(
            "# Covane\n\n[Missing](docs/NOPE.md)\n[Escape](../secret.md)\n",
            encoding="utf-8",
        )
        errors = check_docs.run_checks(self.root)
        self.assertEqual(len(errors), 2)
        self.assertIn("broken link target 'docs/NOPE.md'", errors[0])
        self.assertIn("escapes repository root", errors[1])

    def test_anchor_resolution_duplicates_and_code_ignoring(self) -> None:
        (self.root / "docs" / "DISTRIBUTION.md").write_text(
            "# Distribution\n\n## Repeated\n\n## Repeated\n\n```markdown\n# Fake Heading\n[bad](missing.md)\n```\n",
            encoding="utf-8",
        )
        (self.root / "AGENTS.md").write_text(
            "# Working\n\n`[ignored](nope.md)`\n"
            "[Second](docs/DISTRIBUTION.md#repeated-1)\n"
            "[Fake](docs/DISTRIBUTION.md#fake-heading)\n"
            "[Missing](docs/DISTRIBUTION.md#does-not-exist)\n",
            encoding="utf-8",
        )
        errors = check_docs.run_checks(self.root)
        self.assertEqual(len(errors), 2)
        self.assertIn("#fake-heading", errors[0])
        self.assertIn("#does-not-exist", errors[1])

    def test_multiline_links_and_inline_backtick_spans(self) -> None:
        (self.root / "README.md").write_text(
            "# Covane\n\n"
            "![Wrapped\nmissing](docs/assets/missing.png)\n\n"
            "[Wrapped\nvalid](docs/DISTRIBUTION.md#releases)\n\n"
            "`[Wrapped\nignored](docs/NOPE.md)`\n\n"
            "```foo``` inline code\n"
            "[After inline backticks](docs/ALSO_MISSING.md)\n",
            encoding="utf-8",
        )
        errors = check_docs.run_checks(self.root)
        self.assertEqual(len(errors), 2)
        self.assertIn("README.md:4: broken link target 'docs/assets/missing.png'", errors[0])
        self.assertIn("README.md:13: broken link target 'docs/ALSO_MISSING.md'", errors[1])

    def test_retired_design_file_plans_dir_and_refs_rejected(self) -> None:
        (self.root / "docs" / "DESIGN.md").write_text("# Retired\n", encoding="utf-8")
        (self.root / "docs" / "plans").mkdir()
        (self.root / "docs" / "plans" / "old.md").write_text("# Old\n", encoding="utf-8")
        (self.root / "Sources").mkdir()
        (self.root / "Sources" / "App.swift").write_text("// See docs/DESIGN.md D1\n", encoding="utf-8")
        (self.root / "docs" / "archive" / "plans" / "old.md").write_text("See ../DESIGN.md\n", encoding="utf-8")
        (self.root / "scripts").mkdir()
        (self.root / "scripts" / "check-docs.py").write_text("# Mentions DESIGN.md\n", encoding="utf-8")
        (self.root / "scripts" / "test-check-docs.py").write_text("# Fixture DESIGN.md\n", encoding="utf-8")
        (self.root / "NOTES.md").write_text("Historical report-design.md filename.\n", encoding="utf-8")

        errors = check_docs.run_checks(self.root)
        self.assertTrue(any("docs/DESIGN.md: retired file" in e for e in errors))
        self.assertTrue(any("docs/plans/old.md" in e for e in errors))
        self.assertTrue(any("Sources/App.swift:1: retired 'DESIGN.md' reference" in e for e in errors))
        self.assertFalse(any(e.startswith("docs/archive/") for e in errors))
        self.assertFalse(any(e.startswith("scripts/") for e in errors))
        self.assertFalse(any(e.startswith("NOTES.md") for e in errors))

    def test_retired_refs_respect_gitignore_and_non_git_nested_root(self) -> None:
        (self.root / ".gitignore").write_text("build/\n", encoding="utf-8")
        self._init_git_repo()
        (self.root / "build" / "nested").mkdir(parents=True)
        (self.root / "build" / "generated.swift").write_text("// DESIGN.md\n", encoding="utf-8")
        self.assertEqual(check_docs.run_checks(self.root), [])

        (self.root / "NewFile.swift").write_text("// DESIGN.md\n", encoding="utf-8")
        errors = check_docs.run_checks(self.root)
        self.assertEqual(len(errors), 1)
        self.assertIn("NewFile.swift:1: retired 'DESIGN.md' reference", errors[0])

        nested = self.root / "build" / "nested"
        (nested / "README.md").write_text("Stale DESIGN.md ref\n", encoding="utf-8")
        self.assertEqual(
            check_docs.run_checks(nested),
            ["README.md:1: retired 'DESIGN.md' reference outside docs/archive/"],
        )

    def test_frozen_archive_allows_pure_rename_and_blocks_edits_and_additions(self) -> None:
        (self.root / "docs" / "plans").mkdir()
        (self.root / "docs" / "plans" / "moved—plan.md").write_text("# Moved\n", encoding="utf-8")
        (self.root / "docs" / "archive" / "plans" / "old.md").write_text("# Old\n", encoding="utf-8")
        base = self._init_git_repo()

        self._git("mv", "docs/plans/moved—plan.md", "docs/archive/plans/moved—plan.md")
        self.assertEqual(check_docs.run_checks(self.root, base=base), [])

        (self.root / "docs" / "archive" / "plans" / "old.md").write_text("# Tampered\n", encoding="utf-8")
        errors = check_docs.run_checks(self.root, base=base)
        self.assertTrue(any("docs/archive/plans/old.md" in e for e in errors))
        self.assertEqual(check_docs.run_checks(self.root, base=base, allow_archive_edits=True), [])

        (self.root / "docs" / "archive" / "plans" / "old.md").write_text("# Old\n", encoding="utf-8")
        (self.root / "docs" / "archive" / "plans" / "new—untracked.md").write_text("# New\n", encoding="utf-8")
        errors = check_docs.run_checks(self.root, base=base)
        self.assertTrue(any("docs/archive/plans/new—untracked.md" in e for e in errors))

    def test_pull_request_merge_commit_diffs_against_first_parent(self) -> None:
        (self.root / "docs" / "archive" / "plans" / "old.md").write_text("# Old\n", encoding="utf-8")
        self._init_git_repo()
        self._git("checkout", "-q", "-b", "topic")
        (self.root / "docs" / "archive" / "plans" / "old.md").write_text("# Edited\n", encoding="utf-8")
        self._git("commit", "-q", "-am", "edit archive")
        self._git("checkout", "-q", "main")
        self._git("merge", "-q", "--no-ff", "topic", "-m", "merge")
        with mock.patch.dict(os.environ, {"GITHUB_EVENT_NAME": "pull_request"}, clear=False):
            errors = check_docs.run_checks(self.root)
        self.assertTrue(any("docs/archive/plans/old.md" in e for e in errors))

    def test_spec_drift_markers(self) -> None:
        (self.root / "docs" / "spec" / "coverage.md").write_text(
            "# Coverage\n\n"
            "- As built: stale phrasing.\n"
            "- TODO: unlinked item.\n"
            "- TODO (#123): linked item.\n"
            "- TODO: https://github.com/edudar-dev/covane/issues/124.\n"
            "- `As built` and `TODO` in inline code are ignored.\n"
            "```\nAs built\nTODO\n```\n",
            encoding="utf-8",
        )
        errors = check_docs.run_checks(self.root)
        self.assertEqual(len(errors), 2)
        self.assertIn("As built", errors[0])
        self.assertIn("unlinked TODO", errors[1])

    def test_decisions_table_validation(self) -> None:
        (self.root / "docs" / "DECISIONS.md").write_text(
            "# Decisions\n\n| ID | Choice | Status |\n|---|---|---|\n"
            "| D1 | Core | Active |\n"
            "| D2 | Old | Superseded by D1 |\n"
            "| D3 | Linked | Superseded by [D1](#decisions) |\n"
            "| D4 | Next | Accepted (unimplemented — #42) |\n"
            "| D5 | Escaped \\| cell \\\\ | Active |\n",
            encoding="utf-8",
        )
        self.assertEqual(check_docs.run_checks(self.root), [])

        (self.root / "docs" / "DECISIONS.md").write_text(
            "# Decisions\n\n| ID | Choice | Status |\n|---|---|---|\n"
            "| D1 | First | Active |\n"
            "| D1 | Duplicate | Active |\n"
            "| D2 | Missing | Superseded by D99 |\n"
            "| D3 | Self | Superseded by D3 |\n"
            "| D4 | Bad | Pending |\n"
            "| D5 | Unlinked | Accepted (unimplemented) |\n"
            "| D6 | Empty | |\n",
            encoding="utf-8",
        )
        errors = check_docs.run_checks(self.root)
        self.assertEqual(len(errors), 6)
        self.assertTrue(any("duplicate decision ID D1" in e for e in errors))
        self.assertTrue(any("unknown target 'D99'" in e for e in errors))
        self.assertTrue(any("cannot supersede itself" in e for e in errors))
        self.assertTrue(any("D4 has invalid Status" in e for e in errors))
        self.assertTrue(any("D5 has invalid Status" in e for e in errors))
        self.assertTrue(any("D6 is missing a Status value" in e for e in errors))

    def test_real_repo_cli_passes(self) -> None:
        repo_root = pathlib.Path(__file__).resolve().parent.parent
        result = subprocess.run(
            [sys.executable, str(repo_root / "scripts" / "check-docs.py")],
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("Docs check passed", result.stdout)


if __name__ == "__main__":
    unittest.main()
