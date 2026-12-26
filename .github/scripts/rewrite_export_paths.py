#!/usr/bin/env python3
"""Rewrite leading workspace path prefixes on `data[].files[].filename` in llvm-cov export JSON."""

import json
import pathlib
import sys


def normalize_prefix(raw: str, label: str) -> str:
    prefix = raw.strip().replace("\\", "/").rstrip("/")
    if not prefix:
        raise ValueError(f"{label} must be a non-empty non-root directory path, not {raw!r}.")
    return prefix


def rewrite_export_paths(export: dict, from_prefix: str, to_prefix: str) -> int:
    source = normalize_prefix(from_prefix, "from-prefix")
    destination = normalize_prefix(to_prefix, "to-prefix")
    data = export.get("data")
    if not isinstance(data, list):
        raise ValueError("Expected export JSON 'data' to be a list.")
    source_with_slash = source + "/"
    rewritten = 0
    for entry in data:
        if not isinstance(entry, dict):
            raise ValueError("Expected each export 'data' entry to be an object.")
        files = entry.get("files")
        if not isinstance(files, list):
            raise ValueError("Expected export entry 'files' to be a list.")
        for file_entry in files:
            if not isinstance(file_entry, dict):
                raise ValueError("Expected each export file entry to be an object.")
            filename = file_entry.get("filename")
            if not isinstance(filename, str):
                continue
            if filename.startswith(source_with_slash):
                file_entry["filename"] = destination + filename[len(source) :]
                rewritten += 1
    if rewritten == 0:
        raise ValueError(f"No export file paths matched prefix {source_with_slash!r}.")
    return rewritten


def main(argv: list[str]) -> int:
    if len(argv) != 5:
        print(
            "usage: rewrite_export_paths.py <input.json> <output.json> <from-prefix> <to-prefix>",
            file=sys.stderr,
        )
        return 64
    input_path, output_path, from_prefix, to_prefix = argv[1:]
    try:
        export = json.loads(pathlib.Path(input_path).read_text(encoding="utf-8"))
        if not isinstance(export, dict):
            raise ValueError("Expected export JSON root to be an object.")
        count = rewrite_export_paths(export, from_prefix, to_prefix)
        destination = pathlib.Path(output_path)
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_text(json.dumps(export), encoding="utf-8")
    except (OSError, ValueError) as exc:
        print(f"rewrite_export_paths: {exc}", file=sys.stderr)
        return 1
    print(f"Rewrote {count} export file path(s).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
