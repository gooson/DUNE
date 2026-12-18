#!/usr/bin/env python3
"""Run simulator tests exclusively or in up to four isolated worktrees."""

from __future__ import annotations

import fcntl
from contextlib import suppress
import hashlib
import json
import math
import os
from pathlib import Path
import stat
import subprocess
import sys
import tempfile
import time


LOCK_FD_ENV = "DUNE_SIM_TEST_LOCK_FD"
WORKTREE_LOCK_FD_ENV = "DUNE_SIM_TEST_WORKTREE_LOCK_FD"
SLOT_LOCK_FD_ENV = "DUNE_SIM_TEST_SLOT_LOCK_FD"
SLOT_ENV = "DUNE_SIM_TEST_SLOT"
WAIT_SECONDS_ENV = "DUNE_SIM_TEST_LOCK_WAIT_SECONDS"
SCOPE_ENV = "DUNE_SIM_TEST_LOCK_SCOPE"
STATUS_FILE_ENV = "DUNE_SIM_TEST_LOCK_STATUS_FILE"
SLOT_COUNT = 4
POLL_SECONDS = 0.2


def git_directory(root: Path, option: str) -> Path:
    output = subprocess.check_output(
        ["git", "-C", str(root), "rev-parse", "--path-format=absolute", option],
        stderr=subprocess.PIPE,
    )
    # Git emits one path followed by LF. The path itself may contain whitespace.
    path = Path(os.fsdecode(output.removesuffix(b"\n")))
    if not path.is_absolute():
        raise ValueError(f"Git {option} did not return an absolute path")
    path = path.resolve(strict=True)
    if not path.is_dir():
        raise ValueError(f"Git {option} did not return a directory: {path}")
    return path


def lock_path(root: Path) -> Path:
    common_dir = git_directory(root, "--git-common-dir")
    identity = hashlib.sha256(os.fsencode(common_dir)).hexdigest()
    return Path("/tmp") / f"dune-simulator-test-{os.getuid()}-{identity}.lock"


def worktree_lock_path(root: Path) -> tuple[Path, bool]:
    top = git_directory(root, "--show-toplevel")
    git_dir = git_directory(root, "--git-dir")
    common_dir = git_directory(root, "--git-common-dir")
    identity = hashlib.sha256(os.fsencode(top)).hexdigest()
    path = Path("/tmp") / f"dune-simulator-test-worktree-{os.getuid()}-{identity}.lock"
    return path, git_dir != common_dir


def check_lock_file(fd: int, path: Path) -> None:
    opened = os.fstat(fd)
    expected = path.lstat()
    if not stat.S_ISREG(opened.st_mode) or not stat.S_ISREG(expected.st_mode):
        raise ValueError("Simulator test lock is not a regular file")
    if opened.st_uid != os.getuid() or expected.st_uid != os.getuid():
        raise ValueError("Simulator test lock has a different owner")
    if (opened.st_dev, opened.st_ino) != (expected.st_dev, expected.st_ino):
        raise ValueError("Simulator test lock descriptor does not match the lock file")


def open_lock(path: Path) -> int:
    original_fd = os.open(path, os.O_CREAT | os.O_RDWR | os.O_NOFOLLOW, 0o600)
    try:
        fd = fcntl.fcntl(original_fd, fcntl.F_DUPFD, 10)
    finally:
        os.close(original_fd)
    check_lock_file(fd, path)
    return fd


def wait_for_lock(label: str, wait_seconds: str | None, deadline: float | None) -> None:
    if deadline is None:
        time.sleep(POLL_SECONDS)
        return
    remaining = deadline - time.monotonic()
    if remaining <= 0:
        raise TimeoutError(f"{label} simulator test lock remained busy for {wait_seconds}s")
    time.sleep(min(POLL_SECONDS, remaining))


def acquire_lock(fd: int, label: str, wait_seconds: str | None, deadline: float | None,
                 mode: int = fcntl.LOCK_EX) -> None:
    if wait_seconds is None:
        print(f"Waiting for {label} simulator test lock...", file=sys.stderr, flush=True)
        fcntl.flock(fd, mode)
        return
    while True:
        try:
            fcntl.flock(fd, mode | fcntl.LOCK_NB)
            return
        except BlockingIOError:
            wait_for_lock(label, wait_seconds, deadline)


def slot_path(repository_path: Path, slot: int) -> Path:
    if not 1 <= slot <= SLOT_COUNT:
        raise ValueError("Invalid simulator test slot")
    return repository_path.with_name(f"{repository_path.stem}-slot-{slot}.lock")


def acquire_slot(repository_path: Path, wait_seconds: str | None,
                 deadline: float | None) -> tuple[int, int]:
    while True:
        for slot in range(1, SLOT_COUNT + 1):
            fd = open_lock(slot_path(repository_path, slot))
            try:
                fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError:
                os.close(fd)
            except OSError:
                os.close(fd)
                raise
            else:
                return slot, fd
        wait_for_lock("parallel slot", wait_seconds, deadline)


def publish_status(stage: str, started: float, slot: int | None = None) -> None:
    name = os.environ.get(STATUS_FILE_ENV)
    if not name:
        return
    path = Path(name)
    temporary = None
    try:
        with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=path.parent,
                                         prefix=f".{path.name}.", delete=False) as stream:
            temporary = Path(stream.name)
            json.dump({"stage": stage, "wait_seconds": round(time.monotonic() - started, 3),
                       "slot": slot}, stream)
        temporary.replace(path)
    except OSError:
        # Progress telemetry must never change the execution or gate result.
        pass
    finally:
        if temporary is not None:
            with suppress(OSError):
                temporary.unlink(missing_ok=True)


def inherited_lock(name: str, path: Path) -> int:
    fd = int(os.environ.get(name, ""))
    check_lock_file(fd, path)
    return fd


def main() -> None:
    if len(sys.argv) < 3:
        raise ValueError("Usage: simulator-test-lock.py ROOT --verify | ROOT [--cleanup] -- COMMAND [ARG ...]")

    root = Path(sys.argv[1]).resolve(strict=True)
    if sys.argv[2] == "--cleanup":
        if len(sys.argv) < 5 or sys.argv[3] != "--":
            raise ValueError("--cleanup requires -- COMMAND [ARG ...]")
        worktree_path, is_linked = worktree_lock_path(root)
        if not is_linked:
            raise ValueError("--cleanup requires a linked Git worktree")
        # Teardown touches only resources owned by this checkout. The same
        # exclusive worktree lock protects it from that checkout's test runner.
        # Do not claim a repository lock or a simulator test slot.
        fd = open_lock(worktree_path)
        acquire_lock(fd, "worktree cleanup", "0", time.monotonic())
        os.set_inheritable(fd, True)
        for name in (LOCK_FD_ENV, WORKTREE_LOCK_FD_ENV, SLOT_LOCK_FD_ENV, SLOT_ENV):
            os.environ.pop(name, None)
        os.execvp(sys.argv[4], sys.argv[4:])

    scope = os.environ.get(SCOPE_ENV, "repository")
    if scope not in ("repository", "worktree"):
        raise ValueError(f"{SCOPE_ENV} must be repository or worktree")
    repository_path = lock_path(root)
    worktree_path, is_linked = worktree_lock_path(root)
    if scope == "worktree" and not is_linked:
        raise ValueError("worktree lock scope requires a linked Git worktree")
    repository_mode = fcntl.LOCK_EX if scope == "repository" else fcntl.LOCK_SH
    if sys.argv[2] == "--verify":
        if len(sys.argv) != 3:
            raise ValueError("--verify takes no arguments")
        worktree_fd = inherited_lock(WORKTREE_LOCK_FD_ENV, worktree_path)
        repository_fd = inherited_lock(LOCK_FD_ENV, repository_path)
        slot_fd = None
        if scope == "worktree":
            slot = int(os.environ.get(SLOT_ENV, ""))
            slot_fd = inherited_lock(SLOT_LOCK_FD_ENV, slot_path(repository_path, slot))
        elif SLOT_LOCK_FD_ENV in os.environ or SLOT_ENV in os.environ:
            raise ValueError("Unexpected inherited simulator slot")
        # Validate every descriptor before touching any lock. With inherited
        # open descriptions, a mode change would also affect the owning runner.
        fcntl.flock(worktree_fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        if slot_fd is not None:
            fcntl.flock(slot_fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        fcntl.flock(repository_fd, repository_mode | fcntl.LOCK_NB)
        return

    if sys.argv[2] != "--" or len(sys.argv) < 4:
        raise ValueError("Expected -- COMMAND [ARG ...]")
    wait_seconds = os.environ.get(WAIT_SECONDS_ENV)
    started = time.monotonic()
    deadline = None
    if wait_seconds is not None:
        try:
            wait_duration = float(wait_seconds)
        except ValueError as error:
            raise ValueError(f"{WAIT_SECONDS_ENV} must be a non-negative number") from error
        if not math.isfinite(wait_duration) or wait_duration < 0:
            raise ValueError(f"{WAIT_SECONDS_ENV} must be a non-negative number")
        deadline = started + wait_duration
    slot = None
    slot_fd = None
    try:
        publish_status("waiting-worktree", started)
        worktree_fd = open_lock(worktree_path)
        acquire_lock(worktree_fd, "worktree", wait_seconds, deadline)
        if scope == "worktree":
            publish_status("waiting-slot", started)
            slot, slot_fd = acquire_slot(repository_path, wait_seconds, deadline)
        publish_status("waiting-repository", started, slot)
        repository_fd = open_lock(repository_path)
        acquire_lock(repository_fd, "repository", wait_seconds, deadline, repository_mode)
    except TimeoutError:
        publish_status("lock-timeout", started)
        raise
    # On a failed acquisition this process exits, releasing any partial locks.
    if slot_fd is not None:
        os.set_inheritable(slot_fd, True)
        os.environ[SLOT_LOCK_FD_ENV] = str(slot_fd)
        os.environ[SLOT_ENV] = str(slot)
    else:
        os.environ.pop(SLOT_LOCK_FD_ENV, None)
        os.environ.pop(SLOT_ENV, None)
    os.set_inheritable(repository_fd, True)
    os.set_inheritable(worktree_fd, True)
    os.environ[LOCK_FD_ENV] = str(repository_fd)
    os.environ[WORKTREE_LOCK_FD_ENV] = str(worktree_fd)
    publish_status("runner-starting", started, slot)
    os.execvp(sys.argv[3], sys.argv[3:])


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, TimeoutError, subprocess.CalledProcessError) as error:
        print(f"Simulator test lock: {error}", file=sys.stderr)
        sys.exit(2)
