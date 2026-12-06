#!/usr/bin/env python3
"""Integration tests for explicit verification receipts in isolated Git repos."""

import hashlib
import json
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
import time
import unittest


HELPER = Path(__file__).resolve().parents[1] / "codex-check.py"
PASS = [sys.executable, "-c", "print('passed')"]


class CodexCheckTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.git("init", "-q")
        (self.root / ".gitignore").write_text(".codex-checks/\n")
        (self.root / "tracked.txt").write_text("original\n")
        self.git("add", ".")
        self.git("-c", "user.name=Test", "-c", "user.email=test@example.com",
                 "commit", "-qm", "init")

    def git(self, *args):
        return subprocess.run(["git", *args], cwd=self.root, check=True,
                              capture_output=True)

    def helper(self, action, command=PASS, context="test-context", content_only=False):
        mode = ["--content-only"] if content_only else []
        return subprocess.run(
            [sys.executable, str(HELPER), action, "unit", "--context", context,
             *mode, "--", *command], cwd=self.root, capture_output=True, text=True
        )

    def test_success_is_explicit_and_reusable(self):
        self.assertNotEqual(self.helper("check").returncode, 0)
        self.assertEqual(self.helper("run").returncode, 0)
        self.assertEqual(self.helper("check").returncode, 0)
        self.assertNotEqual(self.helper("check", context="other").returncode, 0)
        self.assertNotEqual(self.helper("check", command=[sys.executable, "-c", "pass"]).returncode, 0)

    def assert_run_rejects_store_obstruction(self, obstruction):
        command = [sys.executable, "-c",
                   "from pathlib import Path; Path('child-ran').touch()"]
        result = self.helper("run", command=command)
        self.assertEqual(result.returncode, 1)
        self.assertEqual(result.stdout, "")
        self.assertEqual(len(result.stderr.splitlines()), 1, result.stderr)
        self.assertTrue(result.stderr.startswith("verification failed:"), result.stderr)
        self.assertIn(str(obstruction.resolve()), result.stderr)
        self.assertFalse((self.root / "child-ran").exists())

    def test_run_reports_store_file_without_running_command(self):
        store = self.root / ".codex-checks"
        store.write_bytes(b"keep this file")

        self.assert_run_rejects_store_obstruction(store)

        self.assertEqual(store.read_bytes(), b"keep this file")
        store.unlink()
        self.assertEqual(self.helper("run").returncode, 0)
        self.assertEqual(self.helper("check").returncode, 0)

    def test_run_reports_lock_directory_without_running_command(self):
        store = self.root / ".codex-checks"
        key = hashlib.sha256(b"unit").hexdigest()[:24]
        lock = store / f"{key}.lock"
        lock.mkdir(parents=True)

        self.assert_run_rejects_store_obstruction(lock)

        self.assertEqual(list(store.iterdir()), [lock])
        lock.rmdir()
        self.assertEqual(self.helper("run").returncode, 0)
        self.assertEqual(self.helper("check").returncode, 0)

    def test_content_changes_and_deletion_invalidate(self):
        for change in (
            lambda: (self.root / "tracked.txt").write_text("changed\n"),
            lambda: (self.root / "new.txt").write_text("untracked\n"),
            lambda: (self.root / "tracked.txt").unlink(),
        ):
            self.assertEqual(self.helper("run").returncode, 0)
            change()
            self.assertNotEqual(self.helper("check").returncode, 0)
            self.git("reset", "--hard", "-q", "HEAD")
            (self.root / "new.txt").unlink(missing_ok=True)

    def test_failed_rerun_invalidates_success_and_preserves_log(self):
        self.assertEqual(self.helper("run").returncode, 0)
        fail = [sys.executable, "-c", "print('failure detail'); raise SystemExit(7)"]
        result = self.helper("run", command=fail)
        self.assertEqual(result.returncode, 7)
        self.assertNotEqual(self.helper("check").returncode, 0)
        logs = list((self.root / ".codex-checks").glob("*.log"))
        self.assertEqual(len(logs), 2)
        self.assertTrue(any("failure detail" in log.read_text() for log in logs))

    def test_signaled_child_reports_shell_status_and_keeps_failed_receipt(self):
        store = self.root / ".codex-checks"
        for child_signal in (signal.SIGTERM, signal.SIGKILL):
            with self.subTest(child_signal=child_signal.name):
                self.assertEqual(self.helper("run").returncode, 0)
                command = [
                    sys.executable, "-c",
                    "import os, signal, sys; print('before signal', flush=True); "
                    "os.kill(os.getpid(), getattr(signal, sys.argv[1]))",
                    child_signal.name,
                ]
                result = self.helper("run", command=command)
                receipt = json.loads(next(store.glob("*.json")).read_text())
                self.assertEqual(receipt["status"], "failed")
                self.assertEqual(receipt["exit_code"], -child_signal)
                self.assertIn("before signal", (store / receipt["log"]).read_text())
                self.assertIn("before signal", result.stderr)
                self.assertNotEqual(self.helper("check").returncode, 0)
                self.assertEqual(result.returncode, 128 + child_signal)

    def test_non_object_receipt_is_reported_invalid(self):
        self.assertEqual(self.helper("run").returncode, 0)
        receipt = next((self.root / ".codex-checks").glob("*.json"))
        original = receipt.read_bytes()
        for value in ([], None, "success", 1, True):
            with self.subTest(value=value):
                body = json.dumps(value).encode("utf-8")
                receipt.write_bytes(body)
                result = self.helper("check")
                self.assertEqual(result.returncode, 1)
                self.assertEqual(result.stderr.strip(),
                                 "receipt invalid: verification receipt must be a JSON object")
                self.assertEqual(receipt.read_bytes(), body)
        receipt.write_bytes(original)
        self.assertEqual(self.helper("check").returncode, 0)

    def test_git_head_failure_is_reported_as_invalid_receipt(self):
        self.assertEqual(self.helper("run").returncode, 0)
        original_ref = self.git("symbolic-ref", "HEAD").stdout.decode().strip()
        self.git("symbolic-ref", "HEAD", "refs/heads/receipt-test-unborn")

        result = self.helper("check")
        self.assertEqual(result.returncode, 1)
        self.assertIn("receipt invalid:", result.stderr)
        self.assertIn("'rev-parse', 'HEAD'", result.stderr)
        self.assertNotIn("Traceback", result.stderr)

        self.git("symbolic-ref", "HEAD", original_ref)
        self.assertEqual(self.helper("check").returncode, 0)

    def test_missing_log_invalidates(self):
        self.assertEqual(self.helper("run").returncode, 0)
        next((self.root / ".codex-checks").glob("*.log")).unlink()
        self.assertNotEqual(self.helper("check").returncode, 0)

    def test_modified_log_invalidates(self):
        self.assertEqual(self.helper("run").returncode, 0)
        next((self.root / ".codex-checks").glob("*.log")).write_text("replaced")
        self.assertNotEqual(self.helper("check").returncode, 0)

    def test_index_only_change_invalidates(self):
        (self.root / "tracked.txt").write_text("staged\n")
        self.git("add", "tracked.txt")
        (self.root / "tracked.txt").write_text("original\n")
        self.assertEqual(self.helper("run").returncode, 0)
        self.git("reset", "-q", "HEAD", "--", "tracked.txt")
        self.assertNotEqual(self.helper("check").returncode, 0)

    def test_content_only_survives_commit_of_identical_content(self):
        (self.root / "tracked.txt").write_text("new content\n")
        self.git("add", "tracked.txt")
        self.assertEqual(self.helper("run", content_only=True).returncode, 0)
        self.git("-c", "user.name=Test", "-c", "user.email=test@example.com",
                 "commit", "-qm", "next")
        self.assertEqual(self.helper("check", content_only=True).returncode, 0)
        self.assertNotEqual(self.helper("check").returncode, 0)
        (self.root / "tracked.txt").write_text("changed again\n")
        self.assertNotEqual(self.helper("check", content_only=True).returncode, 0)

    def test_default_mode_invalidates_on_head_only_commit(self):
        self.assertEqual(self.helper("run").returncode, 0)
        self.git("-c", "user.name=Test", "-c", "user.email=test@example.com",
                 "commit", "--allow-empty", "-qm", "empty")
        self.assertNotEqual(self.helper("check").returncode, 0)

    def test_content_only_detects_mode_change(self):
        self.assertEqual(self.helper("run", content_only=True).returncode, 0)
        path = self.root / "tracked.txt"
        path.chmod(path.stat().st_mode | 0o111)
        self.assertNotEqual(self.helper("check", content_only=True).returncode, 0)

    def test_change_during_run_prevents_success(self):
        modify = [sys.executable, "-c", "from pathlib import Path; Path('tracked.txt').write_text('during run')"]
        result = self.helper("run", command=modify)
        self.assertEqual(result.returncode, 1)
        self.assertNotEqual(self.helper("check", command=modify).returncode, 0)

    def test_interrupted_run_invalidates_previous_success(self):
        self.assertEqual(self.helper("run").returncode, 0)
        interrupt = [sys.executable, "-c", "import os,signal; os.kill(os.getppid(), signal.SIGKILL)"]
        result = self.helper("run", command=interrupt)
        self.assertNotEqual(result.returncode, 0)
        receipt = next((self.root / ".codex-checks").glob("*.json"))
        self.assertEqual(json.loads(receipt.read_text())["status"], "running")
        self.assertNotEqual(self.helper("check").returncode, 0)

    def test_check_while_running_fails_without_waiting(self):
        slow = [sys.executable, "-c", "import time; time.sleep(2)"]
        process = subprocess.Popen(
            [sys.executable, str(HELPER), "run", "unit", "--context", "test-context",
             "--", *slow], cwd=self.root, stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL
        )
        try:
            deadline = time.monotonic() + 5
            while time.monotonic() < deadline:
                receipts = list((self.root / ".codex-checks").glob("*.json"))
                if receipts and json.loads(receipts[0].read_text())["status"] == "running":
                    break
                time.sleep(0.02)
            else:
                self.fail("run did not write its running receipt")
            started = time.monotonic()
            self.assertNotEqual(self.helper("check", command=slow).returncode, 0)
            self.assertLess(time.monotonic() - started, 1.5)
        finally:
            process.wait(timeout=5)


if __name__ == "__main__":
    unittest.main()
