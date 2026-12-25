#!/usr/bin/env python3
"""Documentation link and retired-reference guardrails for Covane."""
from __future__ import annotations

import argparse
import bisect
import os
import pathlib
import re
import subprocess
import sys
import urllib.parse

SCHEME_RE = re.compile(r"^[a-zA-Z][a-zA-Z0-9+.-]*:")
FENCE_RE = re.compile(r"^(`{3,}|~{3,})(.*)$")
HEADING_RE = re.compile(r"^(#{1,6})\s+(.+?)\s*#*\s*$")
HTML_ANCHOR_RE = re.compile(r'<a\s+(?:[^>]*?\s+)?(?:id|name)=["\']([^"\']+)["\']', re.IGNORECASE)
INLINE_LINK_RE = re.compile(r"!?\[[^\]]*\]\(([^)\n]+)\)")
REF_LINK_RE = re.compile(r"^[ \t]*\[[^\]]+\]:[ \t]+(\S+)", re.MULTILINE)
# Negative lookbehind avoids false positives on filenames such as report-design.md.
RETIRED_DESIGN_REF_RE = re.compile(r"(?<![A-Za-z0-9_-])DESIGN\.md\b", re.IGNORECASE)
EXEMPT_REF_PATHS = frozenset({"scripts/check-docs.py", "scripts/test-check-docs.py"})
SKIPPED_WALK_DIRS = frozenset({".git", ".build", ".claude", "build", "__pycache__"})


def _strip_inline_code(text: str) -> str:
    out: list[str] = []
    i, n = 0, len(text)
    while i < n:
        if text[i] == "`":
            ticks = 1
            while i + ticks < n and text[i + ticks] == "`":
                ticks += 1
            end = text.find("`" * ticks, i + ticks)
            if end != -1:
                out.append("".join("\n" if ch == "\n" else " " for ch in text[i : end + ticks]))
                i = end + ticks
                continue
        out.append(text[i])
        i += 1
    return "".join(out)


def _iter_prose_lines(text: str):
    fence_char: str | None = None
    fence_len = 0
    for lineno, line in enumerate(text.splitlines(), start=1):
        match = FENCE_RE.match(line.lstrip())
        if match:
            marker, info = match.group(1), match.group(2)
            if fence_char is None:
                # CommonMark forbids backticks in backtick-fence info strings (```x``` is inline code).
                if not (marker[0] == "`" and "`" in info):
                    fence_char, fence_len = marker[0], len(marker)
                    continue
            elif marker[0] == fence_char and len(marker) >= fence_len and not info.strip():
                fence_char, fence_len = None, 0
                continue
        if fence_char is None:
            yield lineno, line


def _iter_prose_blocks(text: str):
    block: list[tuple[int, str]] = []
    for lineno, line in _iter_prose_lines(text):
        if not line.strip():
            if block:
                yield block
                block = []
            continue
        if block and lineno != block[-1][0] + 1:
            yield block
            block = []
        block.append((lineno, line))
    if block:
        yield block


def _extract_anchors(md_path: pathlib.Path) -> set[str]:
    anchors: set[str] = set()
    counts: dict[str, int] = {}
    for _, line in _iter_prose_lines(md_path.read_text(encoding="utf-8")):
        anchors.update(HTML_ANCHOR_RE.findall(line))
        heading = HEADING_RE.match(line.strip())
        if heading:
            text = re.sub(r"!?\[([^\]]*)\]\([^)]*\)", r"\1", heading.group(2)).replace("`", "")
            base = re.sub(r"[^\w\s-]", "", text.strip().lower()).replace(" ", "-")
            if base:
                seen = counts.get(base, 0)
                anchors.add(base if seen == 0 else f"{base}-{seen}")
                counts[base] = seen + 1
    return anchors


def _parse_link_target(raw_target: str) -> str:
    target = raw_target.strip()
    if target.startswith("<") and (end := target.find(">")) != -1:
        return target[1:end].strip()
    parts = target.split()
    return parts[0] if parts else ""


def active_doc_files(root: pathlib.Path) -> list[pathlib.Path]:
    """Return active documentation files present under root."""
    candidates = [
        root / "AGENTS.md",
        root / "README.md",
        root / "docs" / "DECISIONS.md",
        root / "docs" / "DISTRIBUTION.md",
        root / "docs" / "archive" / "README.md",
    ]
    files = [path for path in candidates if path.is_file()]
    spec_dir = root / "docs" / "spec"
    if spec_dir.is_dir():
        files.extend(sorted(p for p in spec_dir.rglob("*.md") if p.is_file()))
    return files


def check_markdown_links(root: pathlib.Path, files: list[pathlib.Path]) -> list[str]:
    """Verify relative links and #heading anchors in active Markdown files."""
    errors: list[str] = []
    anchor_cache: dict[pathlib.Path, set[str]] = {}
    resolved_root = root.resolve()
    for doc_path in files:
        rel_doc = doc_path.relative_to(root).as_posix()
        for block in _iter_prose_blocks(doc_path.read_text(encoding="utf-8")):
            line_starts: list[int] = []
            offset = 0
            for _, line in block:
                line_starts.append(offset)
                offset += len(line) + 1
            cleaned = _strip_inline_code("\n".join(line for _, line in block))
            targets = [
                (
                    block[bisect.bisect_right(line_starts, m.start(1)) - 1][0],
                    _parse_link_target(m.group(1)),
                )
                for regex in (INLINE_LINK_RE, REF_LINK_RE)
                for m in regex.finditer(cleaned)
            ]
            for lineno, target in sorted(targets, key=lambda item: item[0]):
                if not target or target.startswith("//") or SCHEME_RE.match(target):
                    continue
                path_part, anchor = target.split("#", 1) if "#" in target else (target, "")
                path_part = urllib.parse.unquote(path_part)
                target_path = (
                    doc_path.resolve() if not path_part else (doc_path.parent / path_part).resolve()
                )
                try:
                    target_path.relative_to(resolved_root)
                except ValueError:
                    errors.append(f"{rel_doc}:{lineno}: link escapes repository root: {target}")
                    continue
                if not target_path.exists():
                    errors.append(f"{rel_doc}:{lineno}: broken link target '{target}'")
                    continue
                if anchor:
                    if target_path.is_dir() or target_path.suffix.lower() != ".md":
                        errors.append(
                            f"{rel_doc}:{lineno}: anchor '#{anchor}' requires a Markdown target: {target}"
                        )
                        continue
                    anchors = anchor_cache.get(target_path)
                    if anchors is None:
                        anchors = _extract_anchors(target_path)
                        anchor_cache[target_path] = anchors
                    if anchor not in anchors:
                        rel_target = target_path.relative_to(resolved_root).as_posix()
                        errors.append(
                            f"{rel_doc}:{lineno}: missing heading anchor '#{anchor}' in {rel_target}"
                        )
    return errors


def _git(root: pathlib.Path, *args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        ["git", "-C", str(root), *args], capture_output=True, text=True, encoding="utf-8", check=False
    )


def _is_git_worktree_root(root: pathlib.Path) -> bool:
    top = _git(root, "rev-parse", "--show-toplevel")
    return (
        top.returncode == 0
        and bool(top.stdout.strip())
        and pathlib.Path(top.stdout.strip()).resolve() == root.resolve()
    )


def _iter_repo_files(root: pathlib.Path) -> list[pathlib.Path]:
    if _is_git_worktree_root(root):
        listed = _git(
            root, "-c", "core.quotepath=false", "ls-files", "-z", "--cached", "--others", "--exclude-standard"
        )
        if listed.returncode == 0:
            return sorted(root / rel for rel in listed.stdout.split("\0") if rel and (root / rel).is_file())
    files: list[pathlib.Path] = []
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = sorted(d for d in dirnames if d not in SKIPPED_WALK_DIRS)
        base = pathlib.Path(dirpath)
        files.extend(base / name for name in sorted(filenames) if (base / name).is_file())
    return files


def check_retired_paths(root: pathlib.Path) -> list[str]:
    """Reject retired docs/DESIGN.md and files under docs/plans/."""
    errors: list[str] = []
    if (root / "docs" / "DESIGN.md").exists():
        errors.append("docs/DESIGN.md: retired file must not exist outside docs/archive/")
    retired_plans = root / "docs" / "plans"
    if retired_plans.exists():
        for item in sorted(p.relative_to(root).as_posix() for p in retired_plans.rglob("*") if p.is_file()):
            errors.append(
                f"{item}: file exists under retired directory docs/plans/ (move to docs/archive/plans/)"
            )
    return errors


def check_retired_design_refs(root: pathlib.Path) -> list[str]:
    """Reject DESIGN.md references outside docs/archive/ and checker scripts."""
    errors: list[str] = []
    for path in _iter_repo_files(root):
        rel = path.relative_to(root).as_posix()
        if rel.startswith("docs/archive/") or rel in EXEMPT_REF_PATHS:
            continue
        try:
            text = path.read_text(encoding="utf-8")
        except (UnicodeDecodeError, OSError):
            continue
        for lineno, line in enumerate(text.splitlines(), start=1):
            if RETIRED_DESIGN_REF_RE.search(line):
                errors.append(f"{rel}:{lineno}: retired 'DESIGN.md' reference outside docs/archive/")
    return errors


def run_checks(root: pathlib.Path) -> list[str]:
    """Run all documentation guardrails against root and return error messages."""
    return [
        *check_retired_paths(root),
        *check_retired_design_refs(root),
        *check_markdown_links(root, active_doc_files(root)),
    ]


def main(argv: list[str] | None = None) -> int:
    """CLI entry point returning 0 on pass and 1 on guardrail errors."""
    parser = argparse.ArgumentParser(description="Validate Covane documentation rules.")
    parser.add_argument(
        "--root",
        type=pathlib.Path,
        default=pathlib.Path(__file__).resolve().parent.parent,
        help="Repository root directory.",
    )
    args = parser.parse_args(argv)
    root = args.root.resolve()
    errors = run_checks(root)
    if errors:
        for err in errors:
            print(err, file=sys.stderr)
        print(f"Docs check failed with {len(errors)} error(s).", file=sys.stderr)
        return 1
    print(f"Docs check passed ({len(active_doc_files(root))} active doc file(s) checked).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
