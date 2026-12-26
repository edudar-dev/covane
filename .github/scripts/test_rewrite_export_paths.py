import importlib.util
import json
import pathlib
import tempfile
import unittest

SCRIPT_PATH = pathlib.Path(__file__).with_name("rewrite_export_paths.py")
SPEC = importlib.util.spec_from_file_location("rewrite_export_paths", SCRIPT_PATH)
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


class RewriteExportPathsTests(unittest.TestCase):
    def test_rewrites_matching_filename_prefixes_only(self) -> None:
        export = {
            "type": "llvm.coverage.json.export",
            "version": "3.0.1",
            "data": [
                {
                    "files": [
                        {"filename": "/Users/runner/work/covane/covane/Sources/Core/A.swift"},
                        {"filename": "/Users/runner/work/covane/covane-other/Sources/B.swift"},
                        {"filename": "/opt/swift/include/header.h"},
                    ]
                }
            ],
        }
        count = MODULE.rewrite_export_paths(
            export,
            "/Users/runner/work/covane/covane/",
            "/home/runner/work/covane/covane",
        )
        self.assertEqual(count, 1)
        filenames = [f["filename"] for f in export["data"][0]["files"]]
        self.assertEqual(
            filenames,
            [
                "/home/runner/work/covane/covane/Sources/Core/A.swift",
                "/Users/runner/work/covane/covane-other/Sources/B.swift",
                "/opt/swift/include/header.h",
            ],
        )

    def test_rejects_empty_or_root_prefix(self) -> None:
        export = {"data": [{"files": [{"filename": "/a/b.swift"}]}]}
        with self.assertRaises(ValueError):
            MODULE.rewrite_export_paths(export, "/", "/home/runner")
        with self.assertRaises(ValueError):
            MODULE.rewrite_export_paths(export, "/a", "   ")

    def test_fails_when_no_paths_match_prefix(self) -> None:
        export = {"data": [{"files": [{"filename": "/different/root/A.swift"}]}]}
        with self.assertRaises(ValueError):
            MODULE.rewrite_export_paths(export, "/expected/root", "/linux/root")

    def test_cli_writes_rewritten_json(self) -> None:
        with tempfile.TemporaryDirectory() as tmpdir:
            root = pathlib.Path(tmpdir)
            source = root / "export.json"
            target = root / "out" / "export-linux.json"
            source.write_text(
                json.dumps(
                    {
                        "data": [
                            {"files": [{"filename": "/mac/repo/Sources/Foo.swift", "segments": []}]}
                        ]
                    }
                ),
                encoding="utf-8",
            )
            status = MODULE.main(
                ["rewrite_export_paths.py", str(source), str(target), "/mac/repo", "/linux/repo"]
            )
            self.assertEqual(status, 0)
            decoded = json.loads(target.read_text(encoding="utf-8"))
            self.assertEqual(
                decoded["data"][0]["files"][0]["filename"], "/linux/repo/Sources/Foo.swift"
            )


if __name__ == "__main__":
    unittest.main()
