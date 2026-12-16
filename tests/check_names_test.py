#!/usr/bin/env python3
"""Tests tools/check_names.py with a made-up word list. Run: python3 tests/check_names_test.py"""
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

TOOL = Path(__file__).resolve().parent.parent / "tools" / "check_names.py"


class CheckNames(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.dir = Path(folder.name)
        self.words = self.dir.parent / (self.dir.name + ".sha256")
        self.addCleanup(self.words.unlink, missing_ok=True)
        self.run_tool("--add", input="Zorbelflax\nGrand Quibble Duel\n")
        subprocess.run(["git", "init", "-q", self.dir], check=True)

    def run_tool(self, *args, input=None):
        return subprocess.run([sys.executable, TOOL, "--list", self.words, *args],
                              cwd=self.dir, input=input, text=True, capture_output=True)

    def scan(self, text, name="file.txt"):
        (self.dir / name).write_text(text)
        return self.run_tool()

    def test_finds_every_spelling(self):
        for text in ["zorbelflax", "my ZorbelFlax!", "zorbelflax2", "Zörbelflax", "grand_quibble_duel",
                     "GrandQuibbleDuel", "a Grand\nQuibble duel", "grand-quibble-duel"]:
            with self.subTest(text):
                self.assertEqual(self.scan(text).returncode, 1)

    def test_passes_ordinary_text(self):
        result = self.scan("a grand duel about a quibble")
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_reports_the_line(self):
        self.assertIn("file.txt:3:", self.scan("one\ntwo\nzorbelflax").stderr)

    def test_checks_file_names(self):
        self.assertEqual(self.scan("fine", "zorbelflax_notes.txt").returncode, 1)

    def test_staged_reads_what_will_be_committed(self):
        self.scan("zorbelflax")
        subprocess.run(["git", "add", "."], cwd=self.dir, check=True)
        (self.dir / "file.txt").write_text("cleaned up, but not staged")
        self.assertEqual(self.run_tool("--staged").returncode, 1)

    def test_checks_commit_messages(self):
        (self.dir / "message").write_text("Add zorbelflax")
        self.assertEqual(self.run_tool("--message", "message").returncode, 1)

    def test_an_empty_list_is_an_error(self):
        self.words.write_text("")
        self.assertEqual(self.scan("fine").returncode, 1)


if __name__ == "__main__":
    unittest.main()
