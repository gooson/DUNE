#!/usr/bin/env python3
"""Subprocess tests for repository and opted-in worktree simulator locks."""

import fcntl
import importlib.util
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import time
import unittest


LOCK = Path(__file__).resolve().parents[1] / "lib" / "simulator-test-lock.py"


def git(*args: str, cwd: Path) -> None:
    subprocess.run(["git", *args], cwd=cwd, check=True, capture_output=True)


def wait_for(path: Path, timeout: float = 5) -> None:
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if path.exists():
            return
        time.sleep(0.02)
    raise AssertionError(f"Timed out waiting for {path}")


class SimulatorTestLockTests(unittest.TestCase):
    def setUp(self) -> None:
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.base = Path(self.temp.name)
        self.repo = self.base / "repo"
        self.repo.mkdir()
        git("init", "-q", cwd=self.repo)
        git("-c", "user.name=Test", "-c", "user.email=test@example.com",
            "commit", "--allow-empty", "-qm", "initial", cwd=self.repo)
        self.sibling = self.base / "sibling"
        git("worktree", "add", "--detach", "-q", str(self.sibling), cwd=self.repo)

    def command(self, root: Path, source: str, *args: str, env=None):
        return [sys.executable, str(LOCK), str(root), "--", sys.executable,
                "-c", source, *args]

    def test_sibling_worktrees_are_mutually_exclusive(self) -> None:
        first_started = self.base / "first-started"
        first_release = self.base / "first-release"
        second_started = self.base / "second-started"
        hold = ("import pathlib,sys,time\n"
                "pathlib.Path(sys.argv[1]).touch()\n"
                "release=pathlib.Path(sys.argv[2])\n"
                "while not release.exists(): time.sleep(.02)\n")
        first = subprocess.Popen(self.command(self.repo, hold, str(first_started), str(first_release)),
                                 stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.addCleanup(lambda: first.kill() if first.poll() is None else None)
        wait_for(first_started)
        second = subprocess.Popen(self.command(self.sibling,
                                  "import pathlib,sys; pathlib.Path(sys.argv[1]).touch()",
                                  str(second_started)), stdout=subprocess.DEVNULL,
                                  stderr=subprocess.DEVNULL)
        self.addCleanup(lambda: second.kill() if second.poll() is None else None)
        time.sleep(0.2)
        self.assertFalse(second_started.exists())
        first_release.touch()
        self.assertEqual(first.wait(timeout=5), 0)
        self.assertEqual(second.wait(timeout=5), 0)
        self.assertTrue(second_started.exists())

    def test_repository_runner_blocks_parallel_runner_in_another_worktree(self) -> None:
        first_started = self.base / "repository-started"
        release = self.base / "repository-release"
        first = subprocess.Popen(self.command(self.repo,
            "import pathlib,sys,time; pathlib.Path(sys.argv[1]).touch(); "
            "release=pathlib.Path(sys.argv[2]); "
            "\nwhile not release.exists(): time.sleep(.02)",
            str(first_started), str(release)),
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.addCleanup(lambda: first.kill() if first.poll() is None else None)
        wait_for(first_started)
        result = subprocess.run(self.command(self.sibling, "print('parallel')"),
                                env={**os.environ, "DUNE_SIM_TEST_LOCK_SCOPE": "worktree",
                                     "DUNE_SIM_TEST_LOCK_WAIT_SECONDS": "0.2"},
                                capture_output=True, text=True, timeout=5)
        self.assertEqual(result.returncode, 2, result.stderr)
        self.assertIn("repository simulator test lock remained busy", result.stderr)
        self.assertNotIn("parallel", result.stdout)
        release.touch()
        self.assertEqual(first.wait(timeout=5), 0)

    def test_cleanup_ignores_sibling_repository_lock_but_blocks_on_its_own_runner(self) -> None:
        spec = importlib.util.spec_from_file_location("simulator_lock_fixture", LOCK)
        lock = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(lock)
        repository_fd = lock.open_lock(lock.lock_path(self.repo))
        self.addCleanup(os.close, repository_fd)
        fcntl.flock(repository_fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        probe = """
import os, subprocess, sys
runner = [sys.executable, sys.argv[1], sys.argv[2], "--", sys.executable, "-c", "pass"]
result = subprocess.run(runner, env={**os.environ, "DUNE_SIM_TEST_LOCK_WAIT_SECONDS": "0"},
                        capture_output=True, text=True, timeout=3)
assert result.returncode == 2 and "worktree simulator test lock remained busy" in result.stderr, result
print("cleanup")
"""
        command = [sys.executable, str(LOCK), str(self.sibling), "--cleanup", "--",
                   sys.executable, "-c", probe, str(LOCK), str(self.sibling)]
        result = subprocess.run(command, capture_output=True, text=True, timeout=5)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.strip(), "cleanup")

        worktree_fd = lock.open_lock(lock.worktree_lock_path(self.sibling)[0])
        self.addCleanup(os.close, worktree_fd)
        fcntl.flock(worktree_fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        blocked = subprocess.run(command, capture_output=True, text=True, timeout=5)
        self.assertEqual(blocked.returncode, 2, blocked.stderr)
        self.assertIn("worktree cleanup simulator test lock remained busy", blocked.stderr)
        self.assertEqual(blocked.stdout, "")

    def test_four_slots_and_waiting_fifth_resume_after_release(self) -> None:
        worktrees = [self.sibling]
        for index in range(1, 5):
            checkout = self.base / f"checkout-{index}"
            git("worktree", "add", "--detach", "-q", str(checkout), cwd=self.repo)
            worktrees.append(checkout)
        scope = {**os.environ, "DUNE_SIM_TEST_LOCK_SCOPE": "worktree",
                 "DUNE_SIM_TEST_LOCK_WAIT_SECONDS": "5"}
        release = self.base / "release"
        hold = ("import os,pathlib,sys,time\n"
                "pathlib.Path(sys.argv[1]).write_text(os.environ['DUNE_SIM_TEST_SLOT'])\n"
                "while not pathlib.Path(sys.argv[2]).exists(): time.sleep(.02)\n")

        def start(root, index, release_path):
            proc = subprocess.Popen(self.command(root, hold, str(self.base / f"started-{index}"),
                                                 str(release_path)), env={**scope,
                                     "DUNE_SIM_TEST_LOCK_STATUS_FILE": str(self.base / f"status-{index}")},
                                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            self.addCleanup(proc.wait, timeout=5)
            self.addCleanup(lambda: proc.kill() if proc.poll() is None else None)
            return proc

        first_release = self.base / "first-release"
        holders = [start(root, i, first_release if i == 0 else release)
                   for i, root in enumerate(worktrees[:4])]
        started = [self.base / f"started-{i}" for i in range(4)]
        for path in started:
            wait_for(path)
        self.assertEqual({path.read_text() for path in started}, {"1", "2", "3", "4"})
        repo_wait = subprocess.run(self.command(self.repo, "print('should-not-run')"),
                                   env={**os.environ, "DUNE_SIM_TEST_LOCK_WAIT_SECONDS": "0"},
                                   capture_output=True, text=True, timeout=5)
        self.assertEqual(repo_wait.returncode, 2)
        self.assertIn("repository simulator test lock remained busy", repo_wait.stderr)
        full = subprocess.run(self.command(worktrees[4], "print('should-not-run')"),
                              env={**scope, "DUNE_SIM_TEST_LOCK_WAIT_SECONDS": "0"},
                              capture_output=True, text=True, timeout=5)
        self.assertEqual(full.returncode, 2)
        self.assertIn("parallel slot simulator test lock remained busy", full.stderr)

        fifth = start(worktrees[4], 4, release)
        status_path = self.base / "status-4"
        deadline = time.monotonic() + 4
        while not status_path.exists() or json.loads(status_path.read_text())["stage"] != "waiting-slot":
            if time.monotonic() >= deadline:
                self.fail("The fifth runner did not reach the slot wait")
            time.sleep(.02)
        self.assertFalse((self.base / "started-4").exists())
        first_release.touch()
        self.assertEqual(holders[0].wait(timeout=5), 0)
        wait_for(self.base / "started-4")
        self.assertEqual((self.base / "started-4").read_text(), started[0].read_text())
        self.assertEqual(json.loads(status_path.read_text())["stage"], "runner-starting")
        release.touch()
        for proc in holders[1:] + [fifth]:
            self.assertEqual(proc.wait(timeout=5), 0)

    def test_full_slots_do_not_take_repository_lock_or_enter_standard_runners(self) -> None:
        spec = importlib.util.spec_from_file_location("simulator_lock_fixture", LOCK)
        lock = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(lock)
        repository_path = lock.lock_path(self.repo)
        for slot in range(1, 5):
            fd = lock.open_lock(lock.slot_path(repository_path, slot))
            self.addCleanup(os.close, fd)
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        # These fixtures occupy the slots without a repository lock so an
        # exclusive command exposes any shared lock taken by the slot waiter.
        status_path = self.base / "waiting-slot.json"
        env = {**os.environ, "DUNE_SIM_TEST_LOCK_SCOPE": "worktree",
               "DUNE_SIM_TEST_LOCK_WAIT_SECONDS": "5", "DUNE_SIM_TEST_LOCK_STATUS_FILE": str(status_path)}
        with subprocess.Popen(self.command(self.sibling, "raise SystemExit(87)"), env=env,
                              stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL) as waiter:
            try:
                wait_for(status_path)
                deadline = time.monotonic() + 3
                while json.loads(status_path.read_text())["stage"] != "waiting-slot":
                    if time.monotonic() >= deadline:
                        self.fail("runner did not wait for a slot")
                    time.sleep(.02)
                exclusive = subprocess.run(self.command(self.repo, "pass"),
                    env={**os.environ, "DUNE_SIM_TEST_LOCK_SCOPE": "repository",
                         "DUNE_SIM_TEST_LOCK_WAIT_SECONDS": "0"}, capture_output=True, text=True, timeout=5)
                self.assertEqual(exclusive.returncode, 0, exclusive.stderr)
            finally:
                waiter.terminate()

        scripts = self.sibling / "scripts"
        shutil.copytree(LOCK.parent, scripts / "lib")
        stubs = self.base / "bin"
        stubs.mkdir()
        marker = self.base / "unexpected-device-tool"
        for tool in ("xcrun", "xcodebuild", "xcodegen"):
            stub = stubs / tool
            stub.write_text(f'#!/bin/sh\ntouch "{marker}"\nexit 97\n')
            stub.chmod(0o755)
        for name in ("test-ui.sh", "test-watch-ui.sh", "test-unit.sh"):
            with self.subTest(entrypoint=name):
                script = scripts / name
                shutil.copy2(LOCK.parent.parent / name, script)
                result = subprocess.run([str(script), "--no-regen"], cwd=self.sibling,
                    env={**env, "DUNE_SIM_TEST_LOCK_WAIT_SECONDS": "0",
                         "PATH": f"{stubs}{os.pathsep}{os.environ['PATH']}"},
                    capture_output=True, text=True, timeout=10)
                self.assertEqual(result.returncode, 2, result.stdout + result.stderr)
                self.assertIn("parallel slot simulator test lock remained busy for 0s", result.stderr)
                self.assertFalse(marker.exists())

    def test_invalid_inherited_scope_does_not_change_repository_lock(self) -> None:
        other = self.sibling.with_name("other")
        git("worktree", "add", "--detach", "-q", str(other), cwd=self.repo)
        probe = """
import os, subprocess, sys
lock, root, other, scope = sys.argv[1:]
fds = tuple(int(os.environ['DUNE_SIM_TEST_' + key]) for key in
            ('LOCK_FD', 'WORKTREE_LOCK_FD', 'SLOT_LOCK_FD') if 'DUNE_SIM_TEST_' + key in os.environ)
wrong = 'worktree' if scope == 'repository' else 'repository'
bad_env = dict(os.environ, DUNE_SIM_TEST_LOCK_SCOPE=wrong, DUNE_SIM_TEST_LOCK_WAIT_SECONDS='0')
bad = subprocess.run([sys.executable, lock, root, '--verify'], pass_fds=fds,
                     env=bad_env, capture_output=True, text=True, timeout=3)
assert bad.returncode == 2, bad
competing = subprocess.run([sys.executable, lock, other, '--', sys.executable, '-c', 'pass'],
                           env=bad_env, capture_output=True, text=True, timeout=3)
assert competing.returncode == 2 and 'repository simulator test lock remained busy' in competing.stderr, competing
"""
        for scope in ("repository", "worktree"):
            with self.subTest(scope=scope):
                result = subprocess.run(self.command(self.sibling, probe, str(LOCK), str(self.sibling),
                                                     str(other), scope),
                    env={**os.environ, "DUNE_SIM_TEST_LOCK_SCOPE": scope,
                         "DUNE_SIM_TEST_LOCK_WAIT_SECONDS": "0"}, capture_output=True, text=True, timeout=8)
                self.assertEqual(result.returncode, 0, result.stderr)

    def test_opted_in_same_worktree_remains_exclusive(self) -> None:
        started = self.base / "worktree-started"
        release = self.base / "worktree-release"
        scope = {**os.environ, "DUNE_SIM_TEST_LOCK_SCOPE": "worktree"}
        first = subprocess.Popen(self.command(self.sibling,
            "import pathlib,sys,time; pathlib.Path(sys.argv[1]).touch(); "
            "release=pathlib.Path(sys.argv[2]); "
            "\nwhile not release.exists(): time.sleep(.02)",
            str(started), str(release)), env=scope,
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.addCleanup(lambda: first.kill() if first.poll() is None else None)
        wait_for(started)
        blocked = subprocess.run(self.command(self.sibling, "print('should-not-run')"),
                                 env={**scope, "DUNE_SIM_TEST_LOCK_WAIT_SECONDS": "0.2"},
                                 capture_output=True, text=True, timeout=5)
        self.assertEqual(blocked.returncode, 2)
        self.assertIn("worktree simulator test lock remained busy", blocked.stderr)
        self.assertNotIn("should-not-run", blocked.stdout)
        release.touch()
        self.assertEqual(first.wait(timeout=5), 0)

    def test_repository_runner_blocks_opted_in_same_worktree(self) -> None:
        started = self.base / "repository-linked-started"
        release = self.base / "repository-linked-release"
        first = subprocess.Popen(self.command(self.sibling,
            "import pathlib,sys,time; pathlib.Path(sys.argv[1]).touch(); "
            "release=pathlib.Path(sys.argv[2]); "
            "\nwhile not release.exists(): time.sleep(.02)",
            str(started), str(release)),
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.addCleanup(lambda: first.kill() if first.poll() is None else None)
        wait_for(started)
        blocked = subprocess.run(self.command(self.sibling, "print('should-not-run')"),
                                 env={**os.environ, "DUNE_SIM_TEST_LOCK_SCOPE": "worktree",
                                      "DUNE_SIM_TEST_LOCK_WAIT_SECONDS": "0.2"},
                                 capture_output=True, text=True, timeout=5)
        self.assertEqual(blocked.returncode, 2)
        self.assertIn("worktree simulator test lock remained busy", blocked.stderr)
        release.touch()
        self.assertEqual(first.wait(timeout=5), 0)

    def test_git_paths_with_line_breaks_preserve_lock_identity(self) -> None:
        repo = self.base / "primary\nrepo"
        repo.mkdir()
        git("init", "-q", cwd=repo)
        git("-c", "user.name=Test", "-c", "user.email=test@example.com",
            "commit", "--allow-empty", "-qm", "initial", cwd=repo)
        checkout = self.base / "linked\tcheckout\n"
        git("worktree", "add", "--detach", "-q", str(checkout), cwd=repo)
        nested = checkout / "nested"
        nested.mkdir()
        verify = """
import os
import subprocess
import sys

scope, lock, checkout, repo = sys.argv[1:]
variables = ['DUNE_SIM_TEST_LOCK_FD', 'DUNE_SIM_TEST_WORKTREE_LOCK_FD']
if scope == 'worktree':
    variables.append('DUNE_SIM_TEST_SLOT_LOCK_FD')
fds = tuple(int(os.environ[key]) for key in variables)
subprocess.run([sys.executable, lock, checkout, '--verify'], pass_fds=fds, check=True)
if scope == 'repository':
    other = subprocess.run(
        [sys.executable, lock, repo, '--', sys.executable, '-c', 'pass'],
        capture_output=True, text=True, timeout=3,
    )
    assert other.returncode == 2 and 'repository simulator test lock remained busy' in other.stderr, other
"""
        for scope in ("repository", "worktree"):
            with self.subTest(scope=scope):
                result = subprocess.run(
                    self.command(nested, verify, scope, str(LOCK), str(checkout), str(repo)),
                    env={**os.environ, "DUNE_SIM_TEST_LOCK_SCOPE": scope,
                         "DUNE_SIM_TEST_LOCK_WAIT_SECONDS": "0"},
                    capture_output=True, text=True, timeout=5,
                )
                self.assertEqual(result.returncode, 0, result.stderr)

    def test_argv_and_exit_code_are_preserved(self) -> None:
        arguments = ["one two", "unicode-한글", "--flag"]
        result = subprocess.run(self.command(self.repo,
            "import json,sys; print(json.dumps(sys.argv[1:])); sys.exit(23)",
            *arguments), capture_output=True, text=True)
        self.assertEqual(result.returncode, 23)
        self.assertEqual(json.loads(result.stdout), arguments)

    def test_bounded_wait_fails_while_another_worktree_owns_lock(self) -> None:
        started = self.base / "bounded-first-started"
        release = self.base / "bounded-first-release"
        hold = ("import pathlib,sys,time\n"
                "pathlib.Path(sys.argv[1]).touch()\n"
                "while not pathlib.Path(sys.argv[2]).exists(): time.sleep(.02)\n")
        first = subprocess.Popen(self.command(self.repo, hold, str(started), str(release)),
                                 stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.addCleanup(lambda: first.kill() if first.poll() is None else None)
        wait_for(started)
        result = subprocess.run(self.command(self.sibling, "print('should-not-run')"),
                                env={**os.environ, "DUNE_SIM_TEST_LOCK_WAIT_SECONDS": "0.2"},
                                capture_output=True, text=True, timeout=5)
        self.assertEqual(result.returncode, 2)
        self.assertIn("lock remained busy", result.stderr)
        self.assertNotIn("should-not-run", result.stdout)
        release.touch()
        self.assertEqual(first.wait(timeout=5), 0)

    def test_inherited_descriptor_survives_shell_reentry(self) -> None:
        script = self.base / "runner.sh"
        started = self.base / "shell-child-started"
        release = self.base / "shell-child-release"
        second_started = self.base / "second-runner-started"
        script.write_text(
            "#!/bin/bash\n"
            "set -euo pipefail\n"
            "if [[ -n \"${DUNE_SIM_TEST_LOCK_FD:-}\" ]]; then\n"
            f"    python3 '{LOCK}' '{self.repo}' --verify\n"
            "else\n"
            f"    exec python3 '{LOCK}' '{self.repo}' -- \"$0\" \"$@\"\n"
            "fi\n"
            "python3 -c 'import pathlib,sys,time\n"
            "pathlib.Path(sys.argv[1]).touch()\n"
            "release=pathlib.Path(sys.argv[2])\n"
            "while not release.exists(): time.sleep(.02)' \"$1\" \"$2\"\n"
        )
        script.chmod(0o755)
        first = subprocess.Popen([str(script), str(started), str(release)],
                                 stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.addCleanup(lambda: first.kill() if first.poll() is None else None)
        wait_for(started)
        second = subprocess.Popen(self.command(self.sibling,
                                  "import pathlib,sys; pathlib.Path(sys.argv[1]).touch()",
                                  str(second_started)), stdout=subprocess.DEVNULL,
                                  stderr=subprocess.DEVNULL)
        self.addCleanup(lambda: second.kill() if second.poll() is None else None)
        time.sleep(0.2)
        self.assertFalse(second_started.exists())
        release.touch()
        self.assertEqual(first.wait(timeout=5), 0)
        self.assertEqual(second.wait(timeout=5), 0)
        self.assertTrue(second_started.exists())

    def test_opted_in_inherited_descriptor_verifies_expected_worktree(self) -> None:
        verify = (
            "import os,subprocess,sys; "
            "fds=tuple(int(os.environ['DUNE_SIM_TEST_'+key]) for key in "
            "('LOCK_FD','WORKTREE_LOCK_FD','SLOT_LOCK_FD')); "
            "result=subprocess.run([sys.executable,sys.argv[1],sys.argv[2],"
            "'--verify'],pass_fds=fds,"
            "capture_output=True,text=True); print(result.returncode); "
            "sys.exit(result.returncode)"
        )
        result = subprocess.run(self.command(self.sibling, verify, str(LOCK), str(self.sibling)),
                                env={**os.environ, "DUNE_SIM_TEST_LOCK_SCOPE": "worktree"},
                                capture_output=True, text=True, timeout=5)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.strip(), "0")
        mismatch = subprocess.run(self.command(self.sibling, verify, str(LOCK), str(self.repo)),
                                  env={**os.environ, "DUNE_SIM_TEST_LOCK_SCOPE": "worktree"},
                                  capture_output=True, text=True, timeout=5)
        self.assertEqual(mismatch.returncode, 2)

    def test_lock_released_after_failure_and_interruption(self) -> None:
        failed = subprocess.run(self.command(self.repo, "import sys; sys.exit(19)"),
                                capture_output=True, timeout=5)
        self.assertEqual(failed.returncode, 19)
        started = self.base / "started"
        sleeper = subprocess.Popen(self.command(self.repo,
            "import pathlib,sys,time; pathlib.Path(sys.argv[1]).touch(); time.sleep(30)",
            str(started)), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.addCleanup(lambda: sleeper.kill() if sleeper.poll() is None else None)
        wait_for(started)
        sleeper.terminate()
        self.assertLess(sleeper.wait(timeout=5), 0)
        after = subprocess.run(self.command(self.sibling, "print('acquired')"),
                               capture_output=True, text=True, timeout=5)
        self.assertEqual(after.returncode, 0)
        self.assertEqual(after.stdout.strip(), "acquired")

    def test_invalid_repository_and_stale_guard_fail_closed(self) -> None:
        invalid = subprocess.run(self.command(self.base, "print('ran')"),
                                 capture_output=True, text=True, timeout=5)
        self.assertEqual(invalid.returncode, 2)
        self.assertNotIn("ran", invalid.stdout)
        environment = os.environ.copy()
        environment["DUNE_SIM_TEST_LOCK_FD"] = "99"
        stale = subprocess.run([sys.executable, str(LOCK), str(self.repo), "--verify"],
                               env=environment, capture_output=True, text=True, timeout=5)
        self.assertEqual(stale.returncode, 2)

    def test_invalid_scope_and_nonlinked_opt_in_fail_closed(self) -> None:
        invalid_scope = subprocess.run(self.command(self.sibling, "print('ran')"),
                                       env={**os.environ, "DUNE_SIM_TEST_LOCK_SCOPE": "global"},
                                       capture_output=True, text=True, timeout=5)
        self.assertEqual(invalid_scope.returncode, 2)
        self.assertNotIn("ran", invalid_scope.stdout)
        main_opt_in = subprocess.run(self.command(self.repo, "print('ran')"),
                                     env={**os.environ, "DUNE_SIM_TEST_LOCK_SCOPE": "worktree"},
                                     capture_output=True, text=True, timeout=5)
        self.assertEqual(main_opt_in.returncode, 2)
        self.assertNotIn("ran", main_opt_in.stdout)


if __name__ == "__main__":
    unittest.main()
