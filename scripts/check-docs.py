#!/usr/bin/env python3
"""Documentation and archive-freeze guardrails for Covane."""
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
SPEC_AS_BUILT_RE = re.compile(r"\bAs built\b", re.IGNORECASE)
SPEC_TODO_RE = re.compile(r"\bTODO\b")
ISSUE_REF_RE = re.compile(r"(?:^|[\s(\[/])#\d+\b|https://github\.com/[^/\s]+/[^/\s]+/issues/\d+\b")
DECISION_ID_CELL_RE = re.compile(r"^(?:\*\*)?(D\d+)(?:\*\*)?$")
STATUS_ACTIVE_RE = re.compile(r"^Active$")
STATUS_ACCEPTED_RE = re.compile(
    r"^Accepted\s*\(unimplemented\s*[—–-]\s*(?:\[#\d+\]\([^)]+\)|#\d+)[^)]*\)$"
)
STATUS_SUPERSEDED_RE = re.compile(
    r"^Superseded\s+by\s+(?:\[(D\d+)\]\([^)]+\)|(D\d+))(?:\s*[—–(-].*)?$"
)
FROZEN_ARCHIVE_PREFIX = "docs/archive/plans/"
RETIRED_PLANS_PREFIX = "docs/plans/"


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


def _resolve_git_base(root: pathlib.Path, explicit_base: str | None) -> str | None:
    if explicit_base is not None:
        check = _git(root, "rev-parse", "--verify", f"{explicit_base}^{{commit}}")
        if check.returncode != 0:
            raise ValueError(f"invalid git base ref '{explicit_base}': {check.stderr.strip()}")
        return explicit_base
    if os.environ.get("GITHUB_EVENT_NAME") == "pull_request":
        p1 = _git(root, "rev-parse", "--verify", "HEAD^1^{commit}")
        p2 = _git(root, "rev-parse", "--verify", "HEAD^2^{commit}")
        if p1.returncode == 0 and p2.returncode == 0:
            return "HEAD^1"
    gh_base = os.environ.get("GITHUB_BASE_REF")
    candidates = [f"origin/{gh_base}", "origin/main"] if gh_base else ["origin/main"]
    for ref in candidates:
        if _git(root, "rev-parse", "--verify", f"{ref}^{{commit}}").returncode == 0:
            mb = _git(root, "merge-base", ref, "HEAD")
            if mb.returncode == 0:
                return mb.stdout.strip()
    return "HEAD" if _git(root, "rev-parse", "--verify", "HEAD^{commit}").returncode == 0 else None


def check_frozen_archive(
    root: pathlib.Path,
    base: str | None = None,
    allow_archive_edits: bool = False,
) -> list[str]:
    """Reject edits, additions, or deletions under frozen docs/archive/plans/."""
    if allow_archive_edits or not _is_git_worktree_root(root):
        return []
    try:
        resolved_base = _resolve_git_base(root, base)
    except ValueError as exc:
        return [str(exc)]

    errors: list[str] = []
    if resolved_base is not None:
        diff = _git(
            root, "-c", "core.quotepath=false", "diff", "--name-status", "-z", "-M100%", resolved_base, "--"
        )
        if diff.returncode != 0:
            return [f"git diff failed: {diff.stderr.strip()}"]
        tokens = diff.stdout.rstrip("\0").split("\0") if diff.stdout else []
        idx = 0
        while idx < len(tokens):
            status = tokens[idx]
            if status.startswith(("R", "C")) and idx + 2 < len(tokens):
                old_path, new_path = tokens[idx + 1], tokens[idx + 2]
                idx += 3
                if (
                    status == "R100"
                    and old_path.startswith(RETIRED_PLANS_PREFIX)
                    and new_path.startswith(FROZEN_ARCHIVE_PREFIX)
                ):
                    continue
                if old_path.startswith(FROZEN_ARCHIVE_PREFIX) or new_path.startswith(FROZEN_ARCHIVE_PREFIX):
                    errors.append(f"{new_path}: unauthorized archive change ({status} from {old_path})")
            elif idx + 1 < len(tokens):
                path = tokens[idx + 1]
                idx += 2
                if path.startswith(FROZEN_ARCHIVE_PREFIX):
                    errors.append(f"{path}: unauthorized modification to frozen archive ({status})")
            else:
                break

    untracked = _git(
        root,
        "-c",
        "core.quotepath=false",
        "ls-files",
        "-z",
        "--others",
        "--exclude-standard",
        "--",
        "docs/archive/plans",
    )
    if untracked.returncode == 0:
        for path in untracked.stdout.split("\0"):
            if path:
                errors.append(f"{path}: untracked file in frozen archive")
    return errors


def check_spec_drift_markers(root: pathlib.Path) -> list[str]:
    """Reject temporal drift markers ('As built', unlinked TODO) in docs/spec/."""
    spec_dir = root / "docs" / "spec"
    if not spec_dir.is_dir():
        return []
    errors: list[str] = []
    for path in sorted(p for p in spec_dir.rglob("*.md") if p.is_file()):
        rel = path.relative_to(root).as_posix()
        for lineno, line in _iter_prose_lines(path.read_text(encoding="utf-8")):
            cleaned = _strip_inline_code(line)
            if SPEC_AS_BUILT_RE.search(cleaned):
                errors.append(f"{rel}:{lineno}: banned temporal marker 'As built' in docs/spec/")
            if SPEC_TODO_RE.search(cleaned) and not ISSUE_REF_RE.search(cleaned):
                errors.append(f"{rel}:{lineno}: unlinked TODO in docs/spec/ (link #<issue>)")
    return errors


def _split_markdown_row(line: str) -> list[str]:
    stripped = line.strip()
    cells: list[str] = []
    current: list[str] = []
    i, n, ended_with_pipe = 0, len(stripped), False
    while i < n:
        ch = stripped[i]
        if ch == "\\" and i + 1 < n and stripped[i + 1] in ("|", "\\"):
            current.append("|" if stripped[i + 1] == "|" else "\\\\")
            ended_with_pipe, i = False, i + 2
            continue
        if ch == "|":
            cells.append("".join(current).strip())
            current, ended_with_pipe, i = [], True, i + 1
            continue
        current.append(ch)
        ended_with_pipe, i = False, i + 1
    cells.append("".join(current).strip())
    if stripped.startswith("|") and cells:
        cells = cells[1:]
    if ended_with_pipe and cells:
        cells = cells[:-1]
    return cells


def check_decisions(root: pathlib.Path) -> list[str]:
    """Validate docs/DECISIONS.md IDs, Status values, and supersession targets."""
    decisions_path = root / "docs" / "DECISIONS.md"
    if not decisions_path.is_file():
        return []
    rel = decisions_path.relative_to(root).as_posix()
    lines = list(_iter_prose_lines(decisions_path.read_text(encoding="utf-8")))
    entries: list[tuple[str, int, str | None]] = []
    i = 0
    while i < len(lines):
        _, line = lines[i]
        if "|" in line and i + 1 < len(lines) and re.match(r"^\s*\|?[\s:-]+\|", lines[i + 1][1]):
            headers = [h.lower() for h in _split_markdown_row(line)]
            if "status" in headers:
                status_idx = headers.index("status")
                i += 2
                while i < len(lines) and "|" in lines[i][1] and lines[i][1].strip():
                    row_lineno, row_line = lines[i]
                    cells = _split_markdown_row(row_line)
                    if cells and (id_match := DECISION_ID_CELL_RE.match(cells[0])):
                        status_val = cells[status_idx] if status_idx < len(cells) else None
                        entries.append((id_match.group(1), row_lineno, status_val or None))
                    i += 1
                continue
        i += 1
    if not entries:
        return [f"{rel}:1: no decision entries (D<n>) found"]

    errors: list[str] = []
    seen_ids: dict[str, int] = {}
    for dec_id, lineno, _ in entries:
        if dec_id in seen_ids:
            errors.append(
                f"{rel}:{lineno}: duplicate decision ID {dec_id} (first defined at line {seen_ids[dec_id]})"
            )
        else:
            seen_ids[dec_id] = lineno
    for dec_id, lineno, status in entries:
        if not status:
            errors.append(f"{rel}:{lineno}: decision {dec_id} is missing a Status value")
            continue
        normalized = status.strip("`").strip()
        if STATUS_ACTIVE_RE.match(normalized) or STATUS_ACCEPTED_RE.match(normalized):
            continue
        superseded = STATUS_SUPERSEDED_RE.match(normalized)
        if not superseded:
            errors.append(
                f"{rel}:{lineno}: decision {dec_id} has invalid Status '{status}' "
                "(expected Active, Accepted (unimplemented — #N), or Superseded by Dxx)"
            )
            continue
        target_id = superseded.group(1) or superseded.group(2)
        if target_id == dec_id:
            errors.append(f"{rel}:{lineno}: decision {dec_id} cannot supersede itself")
        elif target_id not in seen_ids:
            errors.append(f"{rel}:{lineno}: decision {dec_id} references unknown target '{target_id}'")
    return errors


def run_checks(
    root: pathlib.Path,
    base: str | None = None,
    allow_archive_edits: bool = False,
) -> list[str]:
    """Run all documentation guardrails against root and return error messages."""
    return [
        *check_retired_paths(root),
        *check_retired_design_refs(root),
        *check_frozen_archive(root, base=base, allow_archive_edits=allow_archive_edits),
        *check_markdown_links(root, active_doc_files(root)),
        *check_spec_drift_markers(root),
        *check_decisions(root),
    ]


def main(argv: list[str] | None = None) -> int:
    """CLI entry point returning 0 on pass and 1 on guardrail errors."""
    parser = argparse.ArgumentParser(description="Validate Covane documentation and archive rules.")
    parser.add_argument(
        "--root",
        type=pathlib.Path,
        default=pathlib.Path(__file__).resolve().parent.parent,
        help="Repository root directory.",
    )
    parser.add_argument(
        "--base",
        default=None,
        help="Git ref to diff frozen docs/archive/plans/ against.",
    )
    parser.add_argument(
        "--allow-archive-edits",
        action="store_true",
        help="Allow edits under frozen docs/archive/plans/.",
    )
    args = parser.parse_args(argv)
    root = args.root.resolve()
    errors = run_checks(root, base=args.base, allow_archive_edits=args.allow_archive_edits)
    if errors:
        for err in errors:
            print(err, file=sys.stderr)
        print(f"Docs check failed with {len(errors)} error(s).", file=sys.stderr)
        return 1
    print(f"Docs check passed ({len(active_doc_files(root))} active doc file(s) checked).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
