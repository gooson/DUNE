"""Behavior tests for explicit pipeline evidence and retry limits."""

import json
import fcntl
import hashlib
import os
import importlib.util
import io
from pathlib import Path
import shutil
import signal
import subprocess
import sys
import tarfile
import tempfile
import time
import unittest
from unittest import mock
from contextlib import redirect_stderr, redirect_stdout


SCRIPT_DIR = Path(__file__).resolve().parents[1]


class PipelineTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        (self.root / "scripts").mkdir()
        for name in ("codex-pipeline.py", "codex-check.py"):
            shutil.copy2(SCRIPT_DIR / name, self.root / "scripts" / name)
        (self.root / ".gitignore").write_text(".codex-checks/\n", encoding="utf-8")
        (self.root / "input.txt").write_text("original\n", encoding="utf-8")
        (self.root / "review.md").write_text("Reviewed change\n", encoding="utf-8")
        self.git("init", "-q")
        self.git("config", "user.name", "Test")
        self.git("config", "user.email", "test@example.invalid")
        self.git("add", ".")
        self.git("commit", "-qm", "fixture")

    def git(self, *args):
        return subprocess.run(["git", *args], cwd=self.root, check=True,
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE)

    def cli(self, *args, timeout=10):
        return subprocess.run([sys.executable, "scripts/codex-pipeline.py", *args],
                              cwd=self.root, text=True, capture_output=True, timeout=timeout)

    def verify_args(self, action="run", ident="unit", command=None, context="fixture"):
        if command is None:
            command = [sys.executable, "-c", "print('ok')"]
        return [action, ident, "--context", context, "--scope", "unit", "--content-only", "--", *command]

    def state(self, ident="unit"):
        import hashlib
        key = hashlib.sha256(ident.encode()).hexdigest()[:24]
        return json.loads((self.root / ".codex-checks" / "pipeline" / f"check-{key}.json").read_text())

    def test_follow_waits_on_one_attempt_and_leaves_receipts_intact(self):
        self.prepare_lock_fixture()
        release = self.store / "release-fixture"
        command = [sys.executable, "scripts/lib/simulator-test-lock.py", str(self.root), "--",
                   sys.executable, "-c", "import time,sys; from pathlib import Path\n"
                   "while not Path(sys.argv[1]).exists(): time.sleep(.02)\nraise SystemExit(7)",
                   str(release)]
        env = {**os.environ, "DUNE_SIM_TEST_LOCK_WAIT_SECONDS": "0"}
        args = self.verify_args(command=command)
        args[args.index("--"):args.index("--")] = ["--timeout", "10"]
        with subprocess.Popen([sys.executable, "scripts/codex-pipeline.py", *args],
                              cwd=self.root, env=env, stdout=subprocess.DEVNULL,
                              stderr=subprocess.DEVNULL) as runner:
            deadline = time.monotonic() + 5
            while not any(json.loads(path.read_text())["stage"] == "runner-starting"
                          for path in self.store.glob("lock-*.json")):
                if time.monotonic() >= deadline:
                    self.fail("runner did not publish lock status")
                time.sleep(.02)
            observer_timeout = self.cli("follow", "unit", "--timeout", "0.1")
            self.assertEqual(observer_timeout.returncode, 124)
            self.assertEqual(self.state()["attempts"][-1]["status"], "running")
            with subprocess.Popen([sys.executable, "scripts/codex-pipeline.py", "follow", "unit", "--timeout", "5"],
                                  cwd=self.root, text=True, stdout=subprocess.PIPE,
                                  stderr=subprocess.PIPE) as observer:
                first = json.loads(observer.stdout.readline())
                release.touch()
                stdout, stderr = observer.communicate(timeout=6)
            self.assertEqual(runner.wait(timeout=5), 1)
        self.assertEqual(observer.returncode, 1, stderr)
        last = json.loads(stdout)
        self.assertEqual(first["status"], "running")
        self.assertEqual(first["simulator_lock"]["stage"], "runner-starting")
        self.assertEqual(last["log"], first["log"])
        self.assertEqual(last["status"], "failed")
        self.assertEqual(last["exit_code"], 7)
        self.assertEqual(self.cli("report").returncode, 0)

    def test_follow_can_read_terminal_success(self):
        result = self.cli(*self.verify_args())
        self.assertEqual(result.returncode, 0, result.stderr)
        follow = self.cli("follow", "unit", "--timeout", "1")
        self.assertEqual(follow.returncode, 0, follow.stderr)
        self.assertEqual(json.loads(follow.stdout)["status"], "success")

    def test_follow_can_pin_attempt_across_later_run(self):
        first = self.cli(*self.verify_args())
        original = self.state()["attempts"][0]["log"]
        self.assertIn(f"started: unit; log: {original}", first.stdout)
        later = self.cli(*self.verify_args(context="new input",
                         command=[sys.executable, "-c", "raise SystemExit(7)"]))
        self.assertEqual(later.returncode, 1, later.stderr)
        latest = self.cli("follow", "unit")
        pinned = self.cli("follow", "unit", "--attempt", original)
        self.assertEqual(json.loads(latest.stdout)["status"], "failed")
        self.assertEqual(pinned.returncode, 0, pinned.stderr)
        self.assertEqual(json.loads(pinned.stdout)["log"], original)
        missing = self.cli("follow", "unit", "--attempt", original.rsplit("-", 1)[0] + "-" + "0" * 32 + ".log")
        self.assertIn("attempt disappeared", missing.stderr)

    def test_disconnected_start_output_does_not_leave_a_running_attempt(self):
        reader, writer = os.pipe()
        os.close(reader)
        try:
            result = subprocess.run([sys.executable, "scripts/codex-pipeline.py", *self.verify_args()],
                                    cwd=self.root, stdout=writer, stderr=subprocess.PIPE, timeout=5)
        finally:
            os.close(writer)
        self.assertNotEqual(result.returncode, 0)
        attempt = self.state()["attempts"][-1]
        self.assertEqual(attempt["status"], "failed")
        self.assertNotIn("child_pgid", attempt)
        next_check = self.cli(*self.verify_args(ident="fresh"))
        self.assertEqual(next_check.returncode, 0, next_check.stderr)

    def test_run_rejects_invalid_existing_check_history_before_launch(self):
        initial = self.cli(*self.verify_args())
        self.assertEqual(initial.returncode, 0, initial.stderr)
        store = self.root / ".codex-checks" / "pipeline"
        [receipt] = store.glob("check-*.json")
        original = self.state()
        [completed] = original["attempts"]
        log_names = {path.name for path in store.glob("check-*.log")}
        marker = self.root / "unexpected-launch"
        command = [
            sys.executable, "-c",
            "from pathlib import Path; Path('unexpected-launch').touch()",
        ]
        cases = (
            (None, "invalid check attempt history"),
            ([], "invalid check attempt history"),
            ([None], "invalid check attempt history"),
            ([{"status": "unknown"}], "invalid check status"),
            ([{}, completed], "invalid check status"),
        )
        for attempts, message in cases:
            with self.subTest(attempts=attempts):
                changed = json.dumps({**original, "attempts": attempts}).encode()
                receipt.write_bytes(changed)
                result = self.cli(*self.verify_args(ident="fresh", command=command))
                self.assertEqual(result.returncode, 1, result.stdout)
                self.assertIn(f"pipeline invalid: {receipt.name}: {message}", result.stderr)
                self.assertNotIn("Traceback", result.stderr)
                self.assertEqual(receipt.read_bytes(), changed)
                self.assertEqual(list(store.glob("check-*.json")), [receipt])
                self.assertEqual({path.name for path in store.glob("check-*.log")}, log_names)
                self.assertFalse(marker.exists())

        receipt.write_text(json.dumps(original), encoding="utf-8")
        restored = self.cli(*self.verify_args(ident="fresh"))
        self.assertEqual(restored.returncode, 0, restored.stderr)

    def test_run_preserves_whitespace_at_end_of_worktree_path(self):
        with tempfile.TemporaryDirectory() as parent:
            for label, suffix in (("space", " "), ("tab", "\t"), ("newline", "\n")):
                with self.subTest(suffix=label):
                    sibling = Path(parent) / label
                    checkout = Path(parent) / (label + suffix)
                    for path in (sibling, checkout):
                        self.git("worktree", "add", "--detach", "--", str(path), "HEAD")
                    (checkout / "input.txt").write_text("whitespace worktree\n", encoding="utf-8")
                    command = [
                        sys.executable, "-c",
                        "from pathlib import Path; print(Path('input.txt').read_text(), end='')",
                    ]
                    result = subprocess.run(
                        [sys.executable, "codex-pipeline.py", *self.verify_args(command=command)],
                        cwd=checkout / "scripts", text=True, capture_output=True, timeout=10,
                    )
                    self.assertEqual(result.returncode, 0, result.stderr)
                    self.assertFalse((sibling / ".codex-checks").exists(), result.stdout)
                    [log] = (checkout / ".codex-checks" / "pipeline").glob("check-*.log")
                    self.assertEqual(log.read_text(encoding="utf-8"), "whitespace worktree\n")

    def prepare_lock_fixture(self):
        self.root = self.root.resolve()
        spec = importlib.util.spec_from_file_location("pipeline_lock_test", SCRIPT_DIR / "codex-pipeline.py")
        pipeline = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(pipeline)
        for name in pipeline.LOCK_SOURCES:
            target = self.root / name
            target.parent.mkdir(exist_ok=True, parents=True)
            shutil.copy2(SCRIPT_DIR.parent / name, target)
        self.git("add", "scripts")
        self.git("commit", "-qm", "reviewed runner fixture")
        self.pipeline = pipeline
        self.store = pipeline.store_for(self.root)
        self.lock_command = ["scripts/test-ui.sh", "--no-regen", "--only-testing", "DUNEUITests/Fake/testCase"]
        return pipeline

    def busy_lock_run(self, context="fixture", retry=False):
        # Only temporary-repository file locks are used. The real runner must
        # exit before any simulator query, build, installation, or test starts.
        spec = importlib.util.spec_from_file_location("lock_fixture", SCRIPT_DIR / "lib/simulator-test-lock.py")
        lock = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(lock)
        path = lock.lock_path(self.root)
        worktree_path, _ = lock.worktree_lock_path(self.root)
        fd = lock.open_lock(path)
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        args = self.verify_args(command=self.lock_command, context=context)
        if retry:
            position = args.index("--")
            args[position:position] = ["--retry-cause", "launch failure", "--remediation", "launch recovered",
                                      "--retry-evidence", "review.md"]
        env = os.environ.copy()
        env["DUNE_SIM_TEST_LOCK_WAIT_SECONDS"] = "0"
        for key in ("DUNE_SIM_TEST_LOCK_FD", "DUNE_SIM_TEST_WORKTREE_LOCK_FD", "DUNE_SIM_TEST_LOCK_SCOPE",
                    "DUNE_UI_WATCHDOG_ACTIVE", "BASH_ENV", "ENV"):
            env.pop(key, None)
        try:
            return subprocess.run([sys.executable, "scripts/codex-pipeline.py", *args], cwd=self.root,
                                  env=env, capture_output=True, text=True, timeout=15)
        finally:
            os.close(fd)
            path.unlink(missing_ok=True)
            worktree_path.unlink(missing_ok=True)

    def archived_lock_attempt(self, number=1, scope="repository"):
        # Synthetic archived receipt, with the same strict shape as the real
        # busy-lock fixture. Negative tests vary one independently checked field.
        p = self.pipeline
        fingerprint = p.CHECK.fingerprint(self.root, True)
        log = f"check-{p.key_for('unit')}-{number:032x}.log"
        output = f"Simulator test lock: {scope} simulator test lock remained busy for 0s\n".encode()
        (self.store / log).write_bytes(output)
        return {"status": "failed", "exit_code": 2, "command": self.lock_command,
                "context": "fixture", "scope": "unit", "content_only": True,
                "before": fingerprint, "after": fingerprint, "before_content": fingerprint,
                "after_content": fingerprint, "log": log, "log_hash": hashlib.sha256(output).hexdigest()}

    def save_lock_history(self, attempts):
        self.pipeline.write_json(self.store / f"check-{self.pipeline.key_for('unit')}.json",
                                 {"schema_version": 1, "id": "unit", "worktree": str(self.root), "attempts": attempts})

    def write_lock_audit(self, attempt):
        audit = {"schema_version": 1, "check_id": "unit", "worktree": str(self.root),
                 "attempt_log": attempt["log"], "attempt_hash": self.pipeline.object_hash(attempt),
                 "source_revision": self.git("rev-parse", "HEAD").stdout.decode().strip(),
                 "provenance": {"kind": "operator-attested", "reviewer": "contract fixture",
                                "source": "Fixture copies reviewed source closure before invocation.",
                                "environment": "Known test Python/PATH, no shell startup hooks; file lock held before start."},
                 "evidence": [{"file": "review.md", "hash": self.pipeline.CHECK.file_hash(self.root / "review.md")}]}
        path = self.root / ".codex-checks" / "lock-audit.json"
        path.write_text(json.dumps(audit))
        return path, audit

    def classify_lock(self):
        return self.cli("defer-lock", "unit", "--audit-file", ".codex-checks/lock-audit.json")

    def test_genuine_prestart_lock_is_audited_non_success_without_history_mutation(self):
        self.prepare_lock_fixture()
        result = self.busy_lock_run()
        self.assertNotEqual(result.returncode, 0, result.stderr)
        original = self.state()
        attempt = original["attempts"][-1]
        self.assertEqual(attempt["exit_code"], 2)
        self.assertEqual((self.store / attempt["log"]).read_bytes(),
                         b"Simulator test lock: repository simulator test lock remained busy for 0s\n")
        self.write_lock_audit(attempt)
        before = self.pipeline.CHECK.fingerprint(self.root)
        result = self.classify_lock()
        self.assertEqual(result.returncode, 1)
        self.assertIn("deferred (operator-attested", result.stdout, result.stderr)
        self.assertEqual(self.state()["attempts"], original["attempts"])
        self.assertEqual(before, self.pipeline.CHECK.fingerprint(self.root))
        report = json.loads(self.cli("status", "unit").stdout)["checks"][0]
        self.assertEqual(report["status"], "deferred")
        self.assertEqual(report["original_status"], "failed")
        self.assertFalse(report["test_success"])
        self.assertNotEqual(self.cli(*self.verify_args("check", command=self.lock_command)).returncode, 0)
        self.assertNotEqual(self.cli("phase", "UI", "passed", "--evidence", "unit").returncode, 0)
        self.assertIn("already recorded", self.classify_lock().stderr)
        # No retry metadata/content change needed for a deferred-only history,
        # but the next invocation must acquire the actual lock again.
        self.assertIn("direct scripts/test-ui.sh", self.cli(*self.verify_args()).stderr)
        again = self.busy_lock_run()
        self.assertNotEqual(again.returncode, 0)
        self.assertEqual(len(self.state()["attempts"]), 2)
        self.assertEqual(self.state()["attempts"][0], original["attempts"][0])

    def test_spoofed_command_output_and_non_lock_failures_rejected(self):
        self.prepare_lock_fixture()
        mutations = [
            ("fake command", {"command": [sys.executable, "-c", "print('lock busy')"]}),
            ("shell wrapper", {"command": ["bash", "scripts/test-ui.sh"]}),
            ("dry run", {"command": ["scripts/test-ui.sh", "--dry-run"]}),
            ("cleanup", {"command": ["scripts/test-ui.sh", "--cleanup-simulators"]}),
            ("unknown argument", {"command": ["scripts/test-ui.sh", "--unknown"]}),
            ("real timeout", {"status": "timeout", "exit_code": None}),
            ("runner timeout", {"exit_code": 124}),
            ("app failure", {"exit_code": 65}),
            ("unknown exit", {"exit_code": None}),
            ("success", {"status": "success", "exit_code": 0}),
            ("changed fingerprint", {"after_content": "0" * 64}),
        ]
        for label, mutation in mutations:
            with self.subTest(label=label):
                attempt = self.archived_lock_attempt()
                attempt.update(mutation)
                self.save_lock_history([attempt])
                self.write_lock_audit(attempt)
                result = self.classify_lock()
                self.assertNotEqual(result.returncode, 0)
                self.assertNotIn("lock_deferrals", self.state(), result.stdout)
        for output in (b"BUILD STARTED\nSimulator test lock: repository simulator test lock remained busy for 0s\n",
                       b"Simulator test lock: repository simulator test lock remained busy for 0s\nTest failed\n",
                       b"Simulator test lock: unknown failure\n", b"", b"Executed 0 tests\n"):
            with self.subTest(output=output):
                attempt = self.archived_lock_attempt()
                (self.store / attempt["log"]).write_bytes(output)
                attempt["log_hash"] = hashlib.sha256(output).hexdigest()
                self.save_lock_history([attempt])
                self.write_lock_audit(attempt)
                self.assertIn("exclusive pre-start", self.classify_lock().stderr)
                self.assertNotIn("lock_deferrals", self.state())

    def test_missing_tampered_symlink_and_wrong_path_logs_rejected(self):
        self.prepare_lock_fixture()
        for kind in ("missing", "tampered", "symlink", "outside"):
            with self.subTest(kind=kind):
                attempt = self.archived_lock_attempt()
                log = self.store / attempt["log"]
                if kind == "missing":
                    log.unlink()
                elif kind == "tampered":
                    log.write_bytes(b"changed")
                elif kind == "symlink":
                    log.unlink()
                    log.symlink_to(self.root / "review.md")
                else:
                    attempt["log"] = "../outside.log"
                self.save_lock_history([attempt])
                self.write_lock_audit(attempt)
                self.assertNotIn("deferred (", self.classify_lock().stdout)
                self.assertNotIn("lock_deferrals", self.state())
                log.unlink(missing_ok=True)

    def test_source_and_provenance_must_be_reviewed_and_bound(self):
        self.prepare_lock_fixture()
        attempt = self.archived_lock_attempt()
        for field, value in (("source_revision", None), ("source_revision", "HEAD"),
                             ("provenance", {}), ("evidence", []), ("attempt_hash", "0" * 64)):
            with self.subTest(field=field, value=value):
                self.save_lock_history([attempt])
                path, audit = self.write_lock_audit(attempt)
                audit[field] = value
                path.write_text(json.dumps(audit))
                self.assertNotIn("deferred (", self.classify_lock().stdout)
                self.assertNotIn("lock_deferrals", self.state())
        for name in ("scripts/test-ui.sh", "scripts/lib/simulator-boot.sh", "scripts/lib/command-deadline.py"):
            with self.subTest(source=name):
                self.save_lock_history([attempt])
                self.write_lock_audit(attempt)
                source = self.root / name
                original = source.read_bytes()
                source.write_bytes(original + b"\n# modified\n")
                self.assertIn("unreviewed", self.classify_lock().stderr)
                source.write_bytes(original)
        source = self.root / "scripts/test-ui.sh"
        original_mode = source.stat().st_mode & 0o777
        source.chmod(original_mode & ~0o111)
        self.assertIn("unreviewed", self.classify_lock().stderr)
        source.chmod(original_mode)
        original = source.read_bytes()
        source.unlink()
        source.symlink_to(SCRIPT_DIR / "test-ui.sh")
        self.assertIn("symlink rejected", self.classify_lock().stderr)
        source.unlink()
        source.write_bytes(original)
        source.chmod(0o755)

    def test_tampered_audit_evidence_history_and_source_revoke_deferral(self):
        self.prepare_lock_fixture()
        attempt = self.archived_lock_attempt()
        self.save_lock_history([attempt])
        audit_path, _ = self.write_lock_audit(attempt)
        self.classify_lock()
        state_path = self.store / f"check-{self.pipeline.key_for('unit')}.json"
        for target in (audit_path, self.root / "review.md", self.store / attempt["log"],
                       self.root / "scripts/lib/simulator-test-lock.py", state_path):
            with self.subTest(target=target.name):
                original = target.read_bytes()
                if target == state_path:
                    changed = json.loads(original)
                    changed["attempts"][0]["context"] = "tampered"
                    target.write_text(json.dumps(changed))
                else:
                    target.write_bytes(original + b"\n")
                status = json.loads(self.cli("status", "unit").stdout)["checks"][0]
                self.assertEqual(status["status"], "invalid-audit")
                result = self.cli(*self.verify_args(command=self.lock_command))
                self.assertNotEqual(result.returncode, 0)
                self.assertEqual(len(self.state()["attempts"]), 1)
                target.write_bytes(original)

    def test_real_failure_before_deferral_still_requires_original_remediation(self):
        self.prepare_lock_fixture()
        failure = self.archived_lock_attempt(1)
        failure.update(exit_code=124, context="original-launch")
        deferred = self.archived_lock_attempt(2)
        deferred.update(context="recovered-launch")
        self.save_lock_history([failure, deferred])
        self.write_lock_audit(deferred)
        self.classify_lock()
        self.assertIn("retry requires", self.cli(*self.verify_args(command=self.lock_command, context="recovered-launch")).stderr)
        unchanged = self.busy_lock_run(context="original-launch", retry=True)
        self.assertIn("changed content or context", unchanged.stderr)
        self.assertEqual(len(self.state()["attempts"]), 2)
        # Compare against the real failure, not the newer deferred attempt.
        allowed = self.busy_lock_run(context="recovered-launch", retry=True)
        self.assertNotEqual(allowed.returncode, 0)
        self.assertEqual(len(self.state()["attempts"]), 3, allowed.stderr)
        self.assertEqual(self.state()["attempts"][:2], [failure, deferred])
        self.assertEqual(self.state()["attempts"][-1]["retry_cause"], "launch failure")
        self.assertEqual(self.state()["attempts"][-1]["exit_code"], 2)

    def test_two_real_failures_plus_deferral_cannot_execute(self):
        self.prepare_lock_fixture()
        failures = [self.archived_lock_attempt(1), self.archived_lock_attempt(2)]
        for failure in failures:
            failure["exit_code"] = 124
        deferred = self.archived_lock_attempt(3, scope="parallel slot")
        self.save_lock_history([*failures, deferred])
        self.write_lock_audit(deferred)
        classified = self.classify_lock()
        self.assertIn("deferred (operator-attested", classified.stdout, classified.stderr)
        result = self.busy_lock_run(context="changed", retry=True)
        self.assertIn("retry limit reached", result.stderr)
        self.assertEqual(self.state()["attempts"], [*failures, deferred])

    def test_reviewed_legacy_source_and_sixty_second_worktree_message(self):
        self.prepare_lock_fixture()
        # Read the reviewed snapshot before writing the historical receipt.
        # Editing today's runner into a legacy fixture drifts when helpers change.
        revision = "a9d4cecc01ec7eef76dcb3c21b6ca6b1b5ae937f"
        repo = SCRIPT_DIR.parent
        shallow = subprocess.check_output(
            ["git", "rev-parse", "--is-shallow-repository"], cwd=repo, text=True,
        ).strip() == "true"
        if shallow and subprocess.run(
            ["git", "cat-file", "-e", revision], cwd=repo, stderr=subprocess.DEVNULL,
        ).returncode:
            self.skipTest("reviewed legacy runner commit is outside the shallow checkout")
        archive = subprocess.check_output(
            ["git", "archive", revision, "--", "scripts/test-ui.sh", "scripts/lib"], cwd=repo,
        )
        with tarfile.open(fileobj=io.BytesIO(archive), mode="r:") as sources:
            members = set(sources.getnames())
            for name in self.pipeline.LOCK_SOURCES:
                target = self.root / name
                if name not in members:
                    target.unlink()
                    continue
                member = sources.getmember(name)
                self.assertTrue(member.isfile(), name)
                with sources.extractfile(member) as source:
                    target.write_bytes(source.read())
                target.chmod(member.mode)
        self.git("add", "scripts")
        self.git("commit", "-qm", "legacy runner fixture")
        self.assertEqual(self.pipeline.lock_source_profile(self.root),
                         "90cbfa3a0ddf8cbd59be62a6f6483251e6f0a2830df5d27ca76563a0b98552dd")
        attempt = self.archived_lock_attempt()
        output = b"Simulator test lock: worktree simulator test lock remained busy for 60s\n"
        (self.store / attempt["log"]).write_bytes(output)
        attempt["log_hash"] = hashlib.sha256(output).hexdigest()
        self.save_lock_history([attempt])
        self.write_lock_audit(attempt)
        self.git("restore", "--source=HEAD^", "--", *self.pipeline.LOCK_SOURCES)
        result = self.classify_lock()
        self.assertEqual(result.returncode, 1)
        self.assertIn("deferred (operator-attested", result.stdout, result.stderr)
        incompatible = self.archived_lock_attempt(2, scope="parallel slot")
        self.save_lock_history([incompatible])
        self.write_lock_audit(incompatible)
        self.assertIn("source predates the parallel slot pool", self.classify_lock().stderr)
        self.assertNotIn("lock_deferrals", self.state())

    def test_unknown_historical_source_is_rejected_even_if_current_source_is_reviewed(self):
        self.prepare_lock_fixture()
        source = self.root / "scripts/lib/simulator-test-lock.py"
        original = source.read_bytes()
        source.write_bytes(original + b"\n# unreviewed historical version\n")
        self.git("add", "scripts")
        self.git("commit", "-qm", "unreviewed historical source")
        source.write_bytes(original)
        attempt = self.archived_lock_attempt()
        self.save_lock_history([attempt])
        self.write_lock_audit(attempt)
        self.assertIn("unreviewed simulator", self.classify_lock().stderr)
        self.assertNotIn("lock_deferrals", self.state())

    def test_later_success_retains_all_audited_history_and_checks_audit_integrity(self):
        self.prepare_lock_fixture()
        old_success = self.archived_lock_attempt(1)
        old_success.update(status="success", exit_code=0)
        deferred = self.archived_lock_attempt(2)
        self.save_lock_history([old_success, deferred])
        audit, _ = self.write_lock_audit(deferred)
        self.classify_lock()
        args = mock.Mock(id="unit", command=self.lock_command, context="fixture", scope="unit",
                         content_only=True, timeout=1, retry_cause=None, remediation=None, retry_evidence=None)
        child = mock.Mock(pid=999999)
        child.wait.return_value = 0
        # Simulate only a successful subprocess return to exercise receipt
        # preservation; this is not claimed as a UI/test execution.
        original_popen = subprocess.Popen

        def execute(command, *positional, **keywords):
            return child if command == self.lock_command else original_popen(command, *positional, **keywords)

        with mock.patch.object(self.pipeline.subprocess, "Popen", side_effect=execute), redirect_stdout(io.StringIO()):
            self.assertEqual(self.pipeline.run_check(self.root, self.store, args), 0)
        self.assertEqual(self.state()["attempts"][:2], [old_success, deferred])
        self.assertTrue((self.store / old_success["log"]).is_file())
        self.assertTrue((self.store / deferred["log"]).is_file())
        self.assertEqual(self.cli(*self.verify_args("check", command=self.lock_command)).returncode, 0)
        audit.write_text(audit.read_text() + "\n")
        self.assertNotEqual(self.cli(*self.verify_args("check", command=self.lock_command)).returncode, 0)

    def test_success_reuse_and_mutation(self):
        args = self.verify_args()
        self.assertEqual(self.cli(*args).returncode, 0)
        self.assertEqual(self.cli(*self.verify_args("check")).returncode, 0)
        self.assertNotEqual(self.cli(*args).returncode, 0)
        (self.root / "input.txt").write_text("changed\n", encoding="utf-8")
        self.assertNotEqual(self.cli(*self.verify_args("check")).returncode, 0)
        self.assertEqual(self.cli(*args).returncode, 0)

    def test_context_and_log_tamper(self):
        self.assertEqual(self.cli(*self.verify_args()).returncode, 0)
        self.assertNotEqual(self.cli(*self.verify_args("check", context="other")).returncode, 0)
        log = self.root / ".codex-checks" / "pipeline" / self.state()["attempts"][-1]["log"]
        log.write_text("tampered", encoding="utf-8")
        self.assertNotEqual(self.cli(*self.verify_args("check")).returncode, 0)

    def test_failure_retry_cap_survives_command_and_context_changes(self):
        fail = [sys.executable, "-c", "raise SystemExit(2)"]
        args = self.verify_args(command=fail)
        self.assertNotEqual(self.cli(*args).returncode, 0)
        retry = ["run", "unit", "--context", "fixed", "--scope", "unit", "--content-only",
                 "--retry-cause", "bad input", "--remediation", "fixed input",
                 "--retry-evidence", "review.md", "--", *fail]
        self.assertNotEqual(self.cli(*retry).returncode, 0)
        self.assertEqual(len(self.state()["attempts"]), 2)
        (self.root / "input.txt").write_text("changed\n", encoding="utf-8")
        third = retry[:]
        third[third.index("fixed")] = "fixed again"
        self.assertNotEqual(self.cli(*third).returncode, 0)
        self.assertEqual(len(self.state()["attempts"]), 2)

    def test_retry_needs_change_and_reason(self):
        fail = [sys.executable, "-c", "raise SystemExit(1)"]
        self.cli(*self.verify_args(command=fail))
        self.assertNotEqual(self.cli(*self.verify_args(command=fail)).returncode, 0)
        retry = ["run", "unit", "--context", "fixture", "--scope", "unit", "--content-only",
                 "--retry-cause", "failure", "--remediation", "claim",
                 "--retry-evidence", "review.md", "--", *fail]
        self.assertNotEqual(self.cli(*retry).returncode, 0)
        self.assertEqual(len(self.state()["attempts"]), 1)

    def test_launch_failure_can_retry_after_restoring_executable(self):
        command = ["./verify-fixture"]
        retry = ["run", "unit", "--context", "fixture", "--scope", "unit", "--content-only",
                 "--retry-cause", "missing executable", "--remediation", "restored executable",
                 "--retry-evidence", "review.md", "--", *command]
        check = self.verify_args("check", command=command)

        failed = self.cli(*self.verify_args(command=command))
        self.assertEqual(failed.returncode, 1, failed.stderr)
        attempt = self.state()["attempts"][0]
        self.assertEqual(attempt["status"], "failed")
        self.assertEqual(attempt.get("after_content"), attempt["before_content"])
        self.assertIsNone(attempt["exit_code"])
        self.assertNotIn("child_pgid", attempt)
        log = self.root / ".codex-checks" / "pipeline" / attempt["log"]
        failure_log = log.read_bytes()
        self.assertIn(b"Could not start verification command:", failure_log)
        self.assertIn(b"verify-fixture", failure_log)
        self.assertEqual(attempt["log_hash"], hashlib.sha256(failure_log).hexdigest())
        checked = self.cli(*check)
        self.assertEqual(checked.returncode, 1, checked.stderr)
        self.assertIn("last check did not succeed", checked.stderr)

        unchanged = self.cli(*retry)
        self.assertEqual(unchanged.returncode, 1, unchanged.stderr)
        self.assertIn("retry requires changed content or context", unchanged.stderr)
        self.assertEqual(self.state()["attempts"], [attempt])

        executable = self.root / "verify-fixture"
        executable.write_text("#!/bin/sh\nexit 0\n", encoding="utf-8")
        executable.chmod(0o755)
        restored = self.cli(*retry)
        self.assertEqual(restored.returncode, 0, restored.stderr)
        attempts = self.state()["attempts"]
        self.assertEqual([entry["status"] for entry in attempts], ["failed", "success"])
        self.assertEqual(attempts[0], attempt)
        self.assertEqual(log.read_bytes(), failure_log)
        checked = self.cli(*check)
        self.assertEqual(checked.returncode, 0, checked.stderr)

    def test_launch_error_is_retained_when_worktree_changes(self):
        spec = importlib.util.spec_from_file_location("pipeline_under_test", SCRIPT_DIR / "codex-pipeline.py")
        pipeline = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(pipeline)
        command = ["./verify-fixture"]
        args = mock.Mock(id="unit", command=command, context="fixture", scope="unit",
                         content_only=True, timeout=1, retry_cause=None, remediation=None, retry_evidence=None)
        root = self.root.resolve()
        original_popen = subprocess.Popen

        def execute(argv, *positional, **keywords):
            if argv == command:
                (root / "input.txt").write_text("changed\n", encoding="utf-8")
                raise FileNotFoundError(2, "No such file or directory", command[0])
            return original_popen(argv, *positional, **keywords)

        with mock.patch.object(pipeline.subprocess, "Popen", side_effect=execute), \
             redirect_stdout(io.StringIO()), redirect_stderr(io.StringIO()):
            self.assertEqual(pipeline.run_check(root, pipeline.store_for(root), args), 1)
        attempt = self.state()["attempts"][0]
        self.assertEqual(attempt["status"], "failed")
        self.assertNotEqual(attempt["before_content"], attempt["after_content"])
        self.assertIn("Could not start verification command:", attempt["reason"])
        self.assertIn("worktree changed during command", attempt["reason"])

    def test_invalid_timeout_rejects_command_before_start(self):
        store = self.root / ".codex-checks" / "pipeline"
        touch_marker = "import sys\nfrom pathlib import Path\nPath(sys.argv[1]).touch()"
        for index, value in enumerate(("nan", "inf", "1e999", "0", "-1", "-inf")):
            with self.subTest(timeout=value):
                ident = f"invalid-timeout-{index}"
                marker = self.root / f"{ident}.txt"
                command = [sys.executable, "-c", touch_marker, str(marker)]
                result = self.cli("run", ident, "--context", "fixture", "--scope", "deadline",
                                  f"--timeout={value}", "--", *command)
                key = hashlib.sha256(ident.encode()).hexdigest()[:24]
                self.assertEqual(
                    (result.returncode, marker.exists(), list(store.glob(f"check-{key}*"))),
                    (1, False, []),
                    result.stdout + result.stderr,
                )
                self.assertIn("timeout must be positive and finite", result.stderr)

    def test_timeout_and_interrupt_cleanup(self):
        sleeper = [sys.executable, "-c", "import time; time.sleep(5)"]
        args = ["run", "slow", "--context", "fixture", "--scope", "unit", "--timeout", "0.2", "--", *sleeper]
        timeout_result = self.cli(*args)
        self.assertNotEqual(timeout_result.returncode, 0)
        self.assertEqual(self.state("slow")["attempts"][-1]["status"], "timeout", timeout_result.stderr)
        command = [sys.executable, "scripts/codex-pipeline.py", "run", "signal", "--context", "fixture",
                   "--scope", "unit", "--", *sleeper]
        process = subprocess.Popen(command, cwd=self.root, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        try:
            deadline = time.monotonic() + 5
            while time.monotonic() < deadline:
                try:
                    attempt = self.state("signal")["attempts"][-1]
                    if attempt.get("status") == "running" and attempt.get("child_pid"):
                        break
                except FileNotFoundError:
                    pass
                time.sleep(0.02)
            else:
                self.fail("signal check did not record a running child within 5s")
            process.send_signal(signal.SIGTERM)
            process.communicate(timeout=5)
            self.assertEqual(self.state("signal")["attempts"][-1]["status"], "interrupted")
            with self.assertRaises(ProcessLookupError):
                os.killpg(attempt["child_pgid"], 0)
        finally:
            if process.poll() is None:
                process.terminate()
                try:
                    process.communicate(timeout=5)
                except subprocess.TimeoutExpired:
                    process.kill()
                    process.communicate(timeout=5)

    def test_timeout_stops_descendant(self):
        marker = self.root / "orphan.txt"
        child = f"import time; from pathlib import Path; time.sleep(1); Path({str(marker)!r}).write_text('orphan')"
        parent = f"import subprocess,sys,time; subprocess.Popen([sys.executable,'-c',{child!r}]); time.sleep(5)"
        result = self.cli("run", "tree", "--context", "fixture", "--scope", "unit",
                          "--timeout", "0.2", "--", sys.executable, "-c", parent)
        self.assertNotEqual(result.returncode, 0)
        time.sleep(1.1)
        self.assertFalse(marker.exists())

    def test_completed_command_rejects_active_descendant(self):
        child = """
import fcntl
from pathlib import Path
import sys
import time

with open(sys.argv[1], "w") as lock:
    fcntl.flock(lock, fcntl.LOCK_EX)
    print("ready", flush=True)
    release = Path(sys.argv[2])
    deadline = time.monotonic() + 10
    while not release.exists() and time.monotonic() < deadline:
        time.sleep(0.01)
"""
        parent = """
import subprocess
import sys

child = subprocess.Popen([sys.executable, "-c", *sys.argv[2:]],
                         stdout=subprocess.PIPE, text=True)
assert child.stdout.readline().strip() == "ready"
child.stdout.close()
sys.exit(int(sys.argv[1]))
"""
        for exit_code in (0, 7):
            with self.subTest(exit_code=exit_code):
                ident = f"completed-{exit_code}"
                lock = self.root / ".codex-checks" / f"{ident}.lock"
                release = lock.with_suffix(".release")
                command = [sys.executable, "-c", parent, str(exit_code), child,
                           str(lock), str(release)]
                try:
                    result = self.cli(*self.verify_args(ident=ident, command=command))
                    self.assertEqual(result.returncode, 1, result.stderr)
                    attempt = self.state(ident)["attempts"][-1]
                    self.assertEqual((attempt["status"], attempt["exit_code"]), ("failed", exit_code))
                    self.assertIn("process group was still active", attempt.get("reason", ""))
                    self.assertIn(attempt["reason"], result.stderr)
                    with lock.open() as fixture_lock:
                        with self.assertRaises(BlockingIOError):
                            fcntl.flock(fixture_lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
                    check = self.cli(*self.verify_args("check", ident=ident, command=command))
                    self.assertEqual(check.returncode, 1)
                    self.assertIn("last check did not succeed", check.stderr)
                    blocked = self.cli(*self.verify_args(ident=f"next-{exit_code}"))
                    self.assertEqual(blocked.returncode, 1)
                    self.assertIn(f"completed check still has a live process group: {ident}",
                                  blocked.stderr)
                finally:
                    release.touch()
                deadline = time.monotonic() + 3
                while True:
                    try:
                        os.killpg(attempt["child_pgid"], 0)
                    except ProcessLookupError:
                        break
                    if time.monotonic() >= deadline:
                        self.fail("fixture process group did not exit after release")
                    time.sleep(0.01)
                next_run = self.cli(*self.verify_args(ident=f"next-{exit_code}"))
                self.assertEqual(next_run.returncode, 0, next_run.stderr)
                self.assertNotIn("pending_group_exit", self.state(ident)["attempts"][-1])

    def test_concurrent_duplicate_rejected(self):
        sleeper = [sys.executable, "-c", "import time; time.sleep(1)"]
        args = self.verify_args(command=sleeper)
        process = subprocess.Popen([sys.executable, "scripts/codex-pipeline.py", *args],
                                   cwd=self.root, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        try:
            time.sleep(0.2)
            duplicate = self.cli(*args)
            self.assertNotEqual(duplicate.returncode, 0)
            self.assertIn("already running", duplicate.stderr)
        finally:
            process.communicate(timeout=5)

    def test_document_and_review_staleness(self):
        self.assertEqual(self.cli("doc", "remember", "input.txt").returncode, 0)
        self.assertEqual(self.cli("doc", "check", "input.txt").returncode, 0)
        self.assertEqual(self.cli("phase", "Review", "passed", "--review-file", "review.md",
                                  "--source", "agent", "--context", "diff", "--scope", "architecture",
                                  "--content-only").returncode, 0)
        self.assertEqual(json.loads(self.cli("report").stdout)["phases"][0]["status"], "passed")
        (self.root / "input.txt").write_text("changed\n", encoding="utf-8")
        self.assertNotEqual(self.cli("doc", "check", "input.txt").returncode, 0)
        self.assertEqual(json.loads(self.cli("report").stdout)["phases"][0]["status"], "stale")

    def test_document_batch_deduplicates_and_reports_only_stale_paths(self):
        recorded = self.cli("doc", "remember", "input.txt", "review.md", "input.txt")
        self.assertEqual(recorded.returncode, 0, recorded.stderr)
        self.assertIn("document hashes recorded: 2", recorded.stdout)
        current = self.cli("doc", "check", "input.txt", "review.md")
        self.assertEqual(current.returncode, 0, current.stderr)
        self.assertIn("document hashes current: 2", current.stdout)
        (self.root / "review.md").write_text("changed", encoding="utf-8")
        stale = self.cli("doc", "check", "input.txt", "review.md")
        self.assertNotEqual(stale.returncode, 0)
        self.assertIn("review.md", stale.stderr)
        self.assertNotIn("input.txt", stale.stderr)

    def test_document_batch_validates_before_recording(self):
        result = self.cli("doc", "remember", "input.txt", "missing.md")
        self.assertNotEqual(result.returncode, 0)
        self.assertNotEqual(self.cli("doc", "check", "input.txt").returncode, 0)

    def test_phase_requires_valid_evidence_or_skip_reason(self):
        self.assertNotEqual(self.cli("phase", "Build", "passed", "--evidence", "missing").returncode, 0)
        self.assertNotEqual(self.cli("phase", "UI", "skipped").returncode, 0)
        self.assertEqual(self.cli(*self.verify_args()).returncode, 0)
        self.assertEqual(self.cli("phase", "Build", "passed", "--evidence", "unit").returncode, 0)
        self.assertEqual(self.cli("phase", "UI", "skipped", "--reason", "no app change").returncode, 0)
        phases = {item["phase"]: item for item in json.loads(self.cli("report").stdout)["phases"]}
        self.assertEqual(phases["Build"]["status"], "passed")
        self.assertEqual(phases["UI"]["status"], "skipped")
        (self.root / "input.txt").write_text("new content\n", encoding="utf-8")
        phases = {item["phase"]: item for item in json.loads(self.cli("report").stdout)["phases"]}
        self.assertEqual(phases["UI"]["status"], "stale")

    def test_report_retains_valid_results_when_other_receipts_are_invalid(self):
        self.assertEqual(self.cli(*self.verify_args()).returncode, 0)
        self.assertEqual(self.cli("phase", "Build", "passed", "--evidence", "unit").returncode, 0)
        store = self.root / ".codex-checks" / "pipeline"
        check_key = hashlib.sha256(b"broken-check").hexdigest()[:24]
        phase_key = hashlib.sha256(b"broken-phase").hexdigest()[:24]
        check_path = store / f"check-{check_key}.json"
        phase_path = store / f"phase-{phase_key}.json"
        check_path.write_bytes(b'{"id":')
        phase_path.write_bytes(b'{"phase":"broken-phase","status":"skipped"}')

        for action in ("report", "status"):
            with self.subTest(action=action):
                result = self.cli(action)
                self.assertEqual(result.returncode, 1)
                self.assertTrue(result.stdout, result.stderr)
                report = json.loads(result.stdout)
                self.assertEqual([(item["id"], item["status"]) for item in report["checks"]],
                                 [("unit", "success")])
                self.assertEqual([(item["phase"], item["status"]) for item in report["phases"]],
                                 [("Build", "passed")])
                self.assertEqual([item["file"] for item in report["invalid_receipts"]],
                                 [check_path.name, phase_path.name])
                self.assertTrue(all(item["reason"] for item in report["invalid_receipts"]))
        self.assertEqual(check_path.read_bytes(), b'{"id":')
        self.assertEqual(phase_path.read_bytes(), b'{"phase":"broken-phase","status":"skipped"}')

    def test_report_retains_readable_receipts_when_git_validation_fails(self):
        args = self.verify_args()
        args.remove("--content-only")
        self.assertEqual(self.cli(*args).returncode, 0)
        self.assertEqual(self.cli("phase", "Build", "passed", "--evidence", "unit").returncode, 0)
        self.assertEqual(self.cli("phase", "Ship", "failed", "--reason", "blocked").returncode, 0)
        original_ref = self.git("symbolic-ref", "HEAD").stdout.decode().strip()
        original_report = self.cli("report")
        self.assertEqual(original_report.returncode, 0, original_report.stderr)
        store = self.root / ".codex-checks" / "pipeline"
        evidence = {path: path.read_bytes() for path in store.iterdir()}
        check_file = f"check-{hashlib.sha256(b'unit').hexdigest()[:24]}.json"
        phase_file = f"phase-{hashlib.sha256(b'Build').hexdigest()[:24]}.json"
        self.git("symbolic-ref", "HEAD", "refs/heads/unborn")
        try:
            for args, invalid_files, readable_phases in (
                (("report",), [check_file, phase_file], ["Ship"]),
                (("status",), [check_file, phase_file], ["Ship"]),
                (("status", "unit"), [check_file], []),
                (("status", "Build"), [phase_file], []),
                (("status", "Ship"), [], ["Ship"]),
            ):
                with self.subTest(args=args):
                    result = self.cli(*args)
                    self.assertEqual(result.returncode, int(bool(invalid_files)), result.stderr)
                    self.assertTrue(result.stdout, result.stderr)
                    report = json.loads(result.stdout)
                    self.assertEqual(report["checks"], [])
                    self.assertEqual([(row["phase"], row["status"]) for row in report["phases"]],
                                     [(name, "failed") for name in readable_phases])
                    invalid = report.get("invalid_receipts", [])
                    self.assertEqual([row["file"] for row in invalid], invalid_files)
                    for row in invalid:
                        self.assertIn("'rev-parse', 'HEAD'", row["reason"])
        finally:
            self.git("symbolic-ref", "HEAD", original_ref)
        restored = self.cli("report")
        self.assertEqual(restored.returncode, 0, restored.stderr)
        self.assertEqual(restored.stdout, original_report.stdout)
        self.assertEqual({path: path.read_bytes() for path in store.iterdir()}, evidence)

    def test_status_reads_only_receipts_for_requested_id(self):
        self.assertEqual(self.cli(*self.verify_args()).returncode, 0)
        self.assertEqual(self.cli("phase", "unit", "passed", "--evidence", "unit").returncode, 0)
        store = self.root / ".codex-checks" / "pipeline"
        key = hashlib.sha256(b"broken").hexdigest()[:24]
        invalid = store / f"check-{key}.json"
        invalid.write_bytes(b'{"id":"broken","attempts":[null]}')
        unrelated_key = hashlib.sha256(b"unrelated").hexdigest()[:24]
        (store / f"phase-{unrelated_key}.json").write_bytes(b'{"phase":')

        result = self.cli("status", "unit")
        self.assertEqual(result.returncode, 0, result.stderr)
        report = json.loads(result.stdout)
        self.assertEqual(set(report), {"checks", "phases"})
        self.assertEqual(report["checks"][0]["status"], "success")
        self.assertEqual(report["phases"][0]["status"], "passed")
        self.assertEqual(json.loads(self.cli("status", "unrecorded").stdout),
                         {"checks": [], "phases": []})

        result = self.cli("status", "broken")
        self.assertEqual(result.returncode, 1)
        self.assertTrue(result.stdout, result.stderr)
        report = json.loads(result.stdout)
        self.assertEqual(report["checks"], [])
        self.assertEqual(report["invalid_receipts"][0]["file"], invalid.name)
        self.assertNotEqual(self.cli(*self.verify_args(action="check", ident="broken")).returncode, 0)
        self.assertNotEqual(self.cli("phase", "Broken", "passed", "--evidence", "broken").returncode, 0)

    def test_status_accepts_an_explicit_empty_id(self):
        self.assertEqual(self.cli(*self.verify_args(ident="")).returncode, 0)
        store = self.root / ".codex-checks" / "pipeline"
        unrelated_key = hashlib.sha256(b"unrelated").hexdigest()[:24]
        (store / f"phase-{unrelated_key}.json").write_bytes(b'{"phase":')

        result = self.cli("status", "")
        self.assertEqual(result.returncode, 0, result.stdout)
        report = json.loads(result.stdout)
        self.assertEqual([(item["id"], item["status"]) for item in report["checks"]], [("", "success")])
        self.assertEqual(report["phases"], [])

    def test_phase_stays_stale_until_the_new_check_is_explicitly_accepted(self):
        run = self.verify_args()
        approve = ("phase", "Work", "passed", "--evidence", "unit")
        self.assertEqual(self.cli(*run).returncode, 0)
        self.assertEqual(self.cli(*approve).returncode, 0)
        phase = json.loads(self.cli("status", "Work").stdout)["phases"][0]
        self.assertEqual(phase["status"], "passed")
        original_log = self.state()["attempts"][-1]["log"]

        (self.root / "input.txt").write_text("new content\n", encoding="utf-8")
        self.assertEqual(json.loads(self.cli("status", "Work").stdout)["phases"][0]["status"], "stale")
        self.assertEqual(self.cli(*run).returncode, 0)

        report = json.loads(self.cli("report").stdout)
        self.assertEqual(report["checks"][0]["status"], "success")
        self.assertNotEqual(report["checks"][0]["log"], original_log)
        self.assertEqual(report["phases"][0]["status"], "stale")
        self.assertIn("phase check receipt changed", report["phases"][0]["reason"])
        self.assertEqual(report["phases"][0]["evidence"]["log"], original_log)
        self.assertEqual(self.cli(*approve).returncode, 0)
        phase = json.loads(self.cli("status", "Work").stdout)["phases"][0]
        self.assertEqual(phase["status"], "passed")
        self.assertEqual(phase["evidence"]["log"], report["checks"][0]["log"])

    def test_legacy_phase_accepts_only_a_check_that_precedes_the_decision(self):
        run = self.verify_args()
        self.assertEqual(self.cli(*run).returncode, 0)
        self.assertEqual(self.cli("phase", "Work", "passed", "--evidence", "unit").returncode, 0)
        key = hashlib.sha256(b"Work").hexdigest()[:24]
        phase_path = self.root / ".codex-checks" / "pipeline" / f"phase-{key}.json"
        legacy = json.loads(phase_path.read_text(encoding="utf-8"))
        legacy["evidence"].pop("log", None)
        phase_path.write_text(json.dumps(legacy), encoding="utf-8")
        self.assertEqual(json.loads(self.cli("status", "Work").stdout)["phases"][0]["status"], "passed")

        (self.root / "input.txt").write_text("new content\n", encoding="utf-8")
        self.assertEqual(self.cli(*run).returncode, 0)
        phase = json.loads(self.cli("status", "Work").stdout)["phases"][0]
        self.assertEqual(phase["status"], "stale")
        self.assertIn("phase check receipt changed", phase["reason"])

    def test_recover_abandoned_running_state(self):
        self.assertEqual(self.cli(*self.verify_args()).returncode, 0)
        import hashlib
        key = hashlib.sha256(b"unit").hexdigest()[:24]
        path = self.root / ".codex-checks" / "pipeline" / f"check-{key}.json"
        state = self.state()
        state["attempts"][-1]["status"] = "running"
        path.write_text(json.dumps(state), encoding="utf-8")
        self.assertEqual(self.cli("recover", "unit", "--reason", "runner terminated").returncode, 0)
        self.assertEqual(self.state()["attempts"][-1]["status"], "interrupted")

    def test_killed_wrapper_cannot_overlap_live_child(self):
        command = [sys.executable, "-c", "import time; time.sleep(1.5)"]
        wrapper = subprocess.Popen([sys.executable, "scripts/codex-pipeline.py",
                                    *self.verify_args(command=command)], cwd=self.root,
                                   stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        try:
            for _ in range(50):
                try:
                    if self.state()["attempts"][-1].get("child_pgid"):
                        break
                except FileNotFoundError:
                    pass
                time.sleep(0.02)
            else:
                self.fail("child process group was not recorded")
            wrapper.kill()
            wrapper.communicate(timeout=5)
            self.assertIn("still alive", self.cli("recover", "unit", "--reason", "wrapper killed").stderr)
            self.assertIn("live process group", self.cli(*self.verify_args(ident="other")).stderr)
            time.sleep(1.6)
            self.assertEqual(self.cli("recover", "unit", "--reason", "wrapper killed").returncode, 0)
            self.assertEqual(self.cli(*self.verify_args(ident="other")).returncode, 0)
        finally:
            if wrapper.poll() is None:
                wrapper.kill()
                wrapper.communicate(timeout=5)

    def test_missing_child_pid_blocks_recovery(self):
        self.cli(*self.verify_args())
        import hashlib
        path = self.root / ".codex-checks" / "pipeline" / f"check-{hashlib.sha256(b'unit').hexdigest()[:24]}.json"
        state = self.state()
        state["attempts"][-1]["status"] = "running"
        state["attempts"][-1].pop("child_pgid")
        path.write_text(json.dumps(state), encoding="utf-8")
        self.assertNotEqual(self.cli("recover", "unit", "--reason", "unknown").returncode, 0)
        self.assertNotEqual(self.cli(*self.verify_args(ident="other")).returncode, 0)

    def test_retry_ignored_evidence_tamper(self):
        fail = [sys.executable, "-c", "raise SystemExit(1)"]
        self.cli(*self.verify_args(command=fail))
        evidence = self.root / ".codex-checks" / "repair.txt"
        evidence.write_text("dependency recovered", encoding="utf-8")
        success = [sys.executable, "-c", "print('fixed')"]
        retry = ["run", "unit", "--context", "fixed", "--scope", "unit", "--content-only",
                 "--retry-cause", "dependency down", "--remediation", "dependency restored",
                 "--retry-evidence", ".codex-checks/repair.txt", "--", *success]
        self.assertEqual(self.cli(*retry).returncode, 0)
        check = self.verify_args("check", command=success, context="fixed")
        self.assertEqual(self.cli(*check).returncode, 0)
        evidence.write_text("altered", encoding="utf-8")
        self.assertIn("retry evidence changed", self.cli(*check).stderr)

    def test_head_and_mode_change_do_not_satisfy_content_retry(self):
        fail = [sys.executable, "-c", "raise SystemExit(1)"]
        self.cli("run", "unit", "--context", "fixture", "--scope", "unit", "--", *fail)
        self.git("commit", "--allow-empty", "-qm", "metadata only")
        retry = ["run", "unit", "--context", "fixture", "--scope", "unit",
                 "--content-only", "--retry-cause", "failed", "--remediation", "claimed repair",
                 "--retry-evidence", "review.md", "--", *fail]
        self.assertIn("changed content or context", self.cli(*retry).stderr)
        self.assertEqual(len(self.state()["attempts"]), 1)

    def test_failure_budget_resets_after_success_and_prunes_old_success(self):
        fail = [sys.executable, "-c", "raise SystemExit(1)"]
        good = [sys.executable, "-c", "print('ok')"]
        self.cli(*self.verify_args(command=fail))
        retry = ["run", "unit", "--context", "repair", "--scope", "unit", "--content-only",
                 "--retry-cause", "first cause", "--remediation", "fixed",
                 "--retry-evidence", "review.md", "--", *good]
        self.assertEqual(self.cli(*retry).returncode, 0)
        first_success_log = self.root / ".codex-checks" / "pipeline" / self.state()["attempts"][-1]["log"]
        (self.root / "input.txt").write_text("new input\n", encoding="utf-8")
        self.assertNotEqual(self.cli(*self.verify_args(command=fail, context="next")).returncode, 0)
        second_retry = retry[:]
        second_retry[second_retry.index("repair")] = "second repair"
        self.assertEqual(self.cli(*second_retry).returncode, 0)
        history = self.state()["attempts"]
        self.assertEqual(len(history), 4)
        self.assertFalse(first_success_log.exists())
        self.assertTrue(history[1]["log_pruned"])
        self.assertIn("command_hash", history[1])
        self.assertNotIn("command", history[1])
        self.assertTrue((self.root / ".codex-checks" / "pipeline" / history[0]["log"]).exists())

    def test_report_caches_fingerprint_and_log_hash(self):
        self.assertEqual(self.cli(*self.verify_args()).returncode, 0)
        self.assertEqual(self.cli("phase", "Build", "passed", "--evidence", "unit").returncode, 0)
        spec = importlib.util.spec_from_file_location("pipeline_under_test", SCRIPT_DIR / "codex-pipeline.py")
        pipeline = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(pipeline)
        fingerprint = pipeline.CHECK.fingerprint
        file_hash = pipeline.CHECK.file_hash
        with mock.patch.object(pipeline.CHECK, "repo_root", return_value=self.root.resolve()), \
             mock.patch.object(pipeline.CHECK, "fingerprint", wraps=fingerprint) as fp, \
             mock.patch.object(pipeline.CHECK, "file_hash", wraps=file_hash) as hashed, \
             mock.patch.object(sys, "argv", ["codex-pipeline.py", "report"]), redirect_stdout(io.StringIO()):
            self.assertEqual(pipeline.main(), 0)
        self.assertEqual(fp.call_count, 1)
        self.assertEqual(hashed.call_count, 1)

        git_error = subprocess.CalledProcessError(128, ["git", "ls-files", "-z", "--cached"])
        output = io.StringIO()
        with mock.patch.object(pipeline.CHECK, "repo_root", return_value=self.root.resolve()), \
             mock.patch.object(pipeline.CHECK, "fingerprint", side_effect=git_error) as fp, \
             mock.patch.object(sys, "argv", ["codex-pipeline.py", "report"]), redirect_stdout(output):
            self.assertEqual(pipeline.main(), 1)
        self.assertEqual(fp.call_count, 1)
        invalid = json.loads(output.getvalue())["invalid_receipts"]
        self.assertEqual(len(invalid), 2)
        self.assertTrue(all(str(git_error) == row["reason"] for row in invalid))

    def test_status_filters_before_validating_other_checks(self):
        self.assertEqual(self.cli(*self.verify_args()).returncode, 0)
        self.assertEqual(self.cli(*self.verify_args(ident="other")).returncode, 0)
        other_log = self.root / ".codex-checks" / "pipeline" / self.state("other")["attempts"][-1]["log"]
        other_log.write_text("tampered", encoding="utf-8")
        status = self.cli("status", "unit")
        self.assertEqual(status.returncode, 0)
        checks = json.loads(status.stdout)["checks"]
        self.assertEqual([item["id"] for item in checks], ["unit"])
        self.assertEqual(checks[0]["status"], "success")

    def test_symlink_store_rejected(self):
        (self.root / ".codex-checks").symlink_to(self.root / "input.txt")
        self.assertNotEqual(self.cli("report").returncode, 0)


if __name__ == "__main__":
    unittest.main()
