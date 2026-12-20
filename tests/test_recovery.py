"""CLI recovery regressions; only disposable files and isolated history are used."""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest


BIN = Path(__file__).resolve().parents[1] / "bin"


class RecoveryTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.work = self.root / "work"
        self.other = self.root / "other"
        self.history = self.root / "history"
        self.work.mkdir()
        self.other.mkdir()
        self.history.mkdir()
        self.env = {**os.environ, "BASH_RENAME_HISTORY_DIR": str(self.history)}

    def run_cli(self, script, *args, cwd=None):
        return subprocess.run(
            ["/bin/bash", str(BIN / script), *map(str, args)],
            cwd=cwd or self.work, env=self.env, capture_output=True, text=True,
            timeout=10,
        )

    def rename(self, *files):
        result = self.run_cli("rename-files.sh", "-p", "prefix:x_", *files)
        self.assertEqual(result.returncode, 0, result.stderr)
        logs = list(self.history.glob("*.log"))
        self.assertEqual(len(logs), 1)
        return logs[0]

    def test_undo_from_another_directory_preserves_contents(self):
        (self.work / "one.txt").write_text("original")
        log = self.rename("one.txt")
        self.assertTrue(all(Path(p).is_absolute() for p in log.read_text().splitlines()))
        (self.other / "x_one.txt").write_text("unrelated")
        result = self.run_cli("undo-rename.sh", cwd=self.other)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((self.work / "one.txt").read_text(), "original")
        self.assertEqual((self.other / "x_one.txt").read_text(), "unrelated")
        self.assertFalse(log.exists())

    def test_symlink_dotdot_renames_the_selected_physical_file(self):
        outside = self.root / "outside"
        (outside / "child").mkdir(parents=True)
        (self.work / "link").symlink_to(outside / "child", target_is_directory=True)
        (outside / "note.txt").write_text("selected")
        (self.work / "note.txt").write_text("unrelated")
        self.rename(self.work / "link" / ".." / "note.txt")
        self.assertFalse((outside / "note.txt").exists())
        self.assertEqual((outside / "x_note.txt").read_text(), "selected")
        self.assertEqual((self.work / "note.txt").read_text(), "unrelated")
        result = self.run_cli("undo-rename.sh", cwd=self.other)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((outside / "note.txt").read_text(), "selected")

    def test_legacy_base_symlink_dotdot_uses_physical_directory(self):
        outside = self.root / "outside"
        (outside / "child").mkdir(parents=True)
        (self.work / "link").symlink_to(outside / "child", target_is_directory=True)
        (outside / "x_note.txt").write_text("selected")
        (self.work / "x_note.txt").write_text("unrelated")
        (self.history / "legacy.log").write_text("note.txt\nx_note.txt\n")
        result = self.run_cli("undo-rename.sh", "--base-dir", self.work / "link" / "..", "legacy")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((outside / "note.txt").read_text(), "selected")
        self.assertEqual((self.work / "x_note.txt").read_text(), "unrelated")

    def test_missing_target_keeps_history_for_later_recovery(self):
        (self.work / "one.txt").write_text("original")
        log = self.rename("one.txt")
        before = log.read_bytes()
        (self.work / "x_one.txt").rename(self.root / "temporarily_unavailable")
        result = self.run_cli("undo-rename.sh")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(log.read_bytes(), before)
        (self.root / "temporarily_unavailable").rename(self.work / "x_one.txt")
        result = self.run_cli("undo-rename.sh", cwd=self.other)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((self.work / "one.txt").read_text(), "original")
        self.assertFalse(log.exists())

    def test_latest_operation_respects_subsecond_mtime(self):
        earlier = self.history / "100.log"
        latest = self.history / "200.log"
        for label, log in [("earlier", earlier), ("latest", latest)]:
            original = self.work / f"{label}.txt"
            renamed = self.work / f"x_{label}.txt"
            renamed.write_text(label)
            log.write_text(f"{original}\n{renamed}\n")
        os.utime(earlier, ns=(1700000000100000000, 1700000000100000000))
        os.utime(latest, ns=(1700000000900000000, 1700000000900000000))
        result = self.run_cli("undo-rename.sh")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((self.work / "latest.txt").read_text(), "latest")
        self.assertTrue((self.work / "x_earlier.txt").exists())
        self.assertTrue(earlier.exists())
        self.assertFalse(latest.exists())

    def test_malformed_history_is_refused_before_any_move(self):
        (self.work / "x_one.txt").write_text("original")
        log = self.history / "malformed.log"
        before = f"{self.work / 'one.txt'}\n{self.work / 'x_one.txt'}\nunfinished".encode()
        log.write_bytes(before)
        result = self.run_cli("undo-rename.sh", "malformed")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(log.read_bytes(), before)
        self.assertTrue((self.work / "x_one.txt").exists())
        self.assertFalse((self.work / "one.txt").exists())

    def test_legacy_relative_history_requires_explicit_original_directory(self):
        (self.work / "x_one.txt").write_text("original")
        (self.other / "x_one.txt").write_text("unrelated")
        log = self.history / "legacy.log"
        before = b"one.txt\nx_one.txt\n"
        log.write_bytes(before)
        result = self.run_cli("undo-rename.sh", "legacy", cwd=self.other)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(log.read_bytes(), before)
        result = self.run_cli("undo-rename.sh", "--base-dir", self.work, "legacy", cwd=self.other)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((self.work / "one.txt").read_text(), "original")
        self.assertEqual((self.other / "x_one.txt").read_text(), "unrelated")

    def test_newline_input_refuses_whole_batch(self):
        (self.work / "one.txt").write_text("one")
        unusual = "two\nparts.txt"
        (self.work / unusual).write_text("two")
        result = self.run_cli("rename-files.sh", "-p", "prefix:x_", "one.txt", unusual)
        self.assertNotEqual(result.returncode, 0)
        self.assertTrue((self.work / "one.txt").exists())
        self.assertTrue((self.work / unusual).exists())
        self.assertEqual(list(self.history.iterdir()), [])

    def test_slash_in_generated_name_is_refused(self):
        (self.work / "one.txt").write_text("one")
        result = self.run_cli("rename-files.sh", "-p", "prefix:folder/", "one.txt")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual((self.work / "one.txt").read_text(), "one")
        self.assertEqual(list(self.history.iterdir()), [])

    def test_dash_name_round_trip_and_dangling_target_protection(self):
        (self.work / "-n.txt").write_text("one")
        self.rename("-n.txt")
        result = self.run_cli("undo-rename.sh")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((self.work / "-n.txt").read_text(), "one")
        (self.work / "x_-n.txt").symlink_to(self.work / "absent")
        result = self.run_cli("rename-files.sh", "-p", "prefix:x_", "-n.txt")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((self.work / "-n.txt").read_text(), "one")
        self.assertTrue((self.work / "x_-n.txt").is_symlink())


if __name__ == "__main__":
    unittest.main()
