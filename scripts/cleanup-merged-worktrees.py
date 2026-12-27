#!/usr/bin/env python3
"""Clean local refs/worktrees only after confirming a merged GitHub PR."""

import argparse
from contextlib import ExitStack, closing, redirect_stderr, redirect_stdout
import fcntl
import hashlib
import importlib.util
import json
import os
import plistlib
from pathlib import Path
import re
import shlex
import shutil
import sqlite3
import stat
import subprocess
import sys
import tempfile


SCRIPTS = Path(__file__).resolve().parent
MARKER = "# DUNE merged-worktree cleanup hook"
LOCAL_GIT_ENV = (
    "GIT_DIR", "GIT_COMMON_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_PREFIX",
    "GIT_OBJECT_DIRECTORY", "GIT_ALTERNATE_OBJECT_DIRECTORIES", "GIT_NAMESPACE",
)
BUNDLE_FILES = (
    "cleanup-merged-worktrees.py", "cleanup-worktree-deriveddata.py",
    "lib/simulator-test-lock.py", "lib/worktree-simulator-registry.py",
    "lib/command-deadline.py",
)


def environment():
    env = os.environ.copy()
    for key in LOCAL_GIT_ENV:
        env.pop(key, None)
    env["DUNE_AUTO_CLEANUP_RUNNING"] = "1"
    env["PYTHONDONTWRITEBYTECODE"] = "1"
    return env


def run(args, *, cwd=None, timeout=15, check=True):
    return subprocess.run(args, cwd=cwd, env=environment(), capture_output=True,
                          text=True, timeout=timeout, check=check)


def git(root, *args, check=True):
    return run(["git", "-C", str(root), *args], check=check)


def ancestor(root, older, newer):
    result = git(root, "merge-base", "--is-ancestor", older, newer, check=False)
    if result.returncode not in (0, 1):
        raise RuntimeError(result.stderr.strip())
    return result.returncode == 0


def load_helper(relative):
    spec = importlib.util.spec_from_file_location("cleanup_helper", SCRIPTS / relative)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def worktrees(root):
    raw = git(root, "worktree", "list", "--porcelain", "-z").stdout
    return [dict((field.partition(" ")[0], field.partition(" ")[2])
                 for field in record.split("\0") if field)
            for record in raw.strip("\0").split("\0\0") if record]


def repository(root):
    url = git(root, "remote", "get-url", "origin").stdout.strip()
    match = re.fullmatch(r"(?:git@github\.com:|https://github\.com/)([\w.-]+/[\w.-]+?)(?:\.git)?", url)
    if match is None:
        raise ValueError("origin must be a github.com SSH or HTTPS repository")
    return match[1]


def merged_pr(root, repo, head, base, connector=None):
    if connector is not None:
        if (connector.get("merged") is not True or connector.get("base") != "main"
                or connector.get("head_repo_full_name") != repo
                or connector.get("head_sha") != head):
            return None
        merge = connector.get("merge_commit_sha", "")
        if (re.fullmatch(r"[0-9a-f]{40,64}", merge) and ancestor(root, merge, base)
                and git(root, "rev-parse", merge + "^2").stdout.strip() == head):
            return connector["number"]
        return None
    result = run(["gh", "api", "--hostname", "github.com",
                  f"repos/{repo}/commits/{head}/pulls?per_page=100"], timeout=10)
    pulls = json.loads(result.stdout)
    if not isinstance(pulls, list):
        raise ValueError("Unexpected GitHub commit pull-request response")
    for pr in pulls:
        if (pr.get("merged_at") and pr.get("state") == "closed"
                and pr.get("base", {}).get("ref") == "main"
                and pr.get("base", {}).get("repo", {}).get("full_name") == repo):
            pr_head = pr.get("head", {}).get("sha", "")
            merge = pr.get("merge_commit_sha", "")
            if (re.fullmatch(r"[0-9a-f]{40,64}", pr_head)
                    and re.fullmatch(r"[0-9a-f]{40,64}", merge)
                    and head == pr_head and ancestor(root, merge, base)):
                return pr["number"]
    return None


def process_uses(path):
    # A failed process inventory must never become permission to delete a checkout.
    processes = run(["ps", "-axo", "command="]).stdout.splitlines()
    if any("xcodebuild" in line and str(path) in line for line in processes):
        return True
    lsof = shutil.which("lsof")
    if lsof is None:
        raise RuntimeError("lsof unavailable; cannot check active files and directories")
    result = run([lsof, "-nP", "-p", f"^{os.getpid()}", "-Fn"], timeout=10, check=False)
    if result.returncode != 0 or not result.stdout.strip():
        raise RuntimeError("Cannot inspect active files and working directories")
    return any(Path(line[1:]).is_relative_to(path)
               for line in result.stdout.splitlines() if line.startswith("n/"))


def archived_owner(path, branch):
    database = Path.home() / ".codex/state_5.sqlite"
    with closing(sqlite3.connect(database.as_uri() + "?mode=ro", uri=True, timeout=1)) as db:
        rows = db.execute(
            "SELECT id, cwd, git_branch, archived, source FROM threads "
            "WHERE cwd = ? OR instr(cwd, ? || '/') = 1 OR git_branch = ?",
            (str(path), str(path), branch)).fetchall()
    owners = set()
    linked = set()
    for thread, cwd, ref, archived, source in rows:
        if source.startswith("{"):
            agent = json.loads(source).get("subagent")
            if isinstance(agent, dict):
                if cwd == str(path) and ref == branch and archived == 1:
                    linked.add(agent.get("thread_spawn", {}).get("parent_thread_id"))
                continue
        if archived != 1:
            return False
        if cwd == str(path):
            owners.add(thread)
            if ref == branch:
                linked.add(thread)
    return path is None or bool(owners & linked)


def verification_files(path, ignored):
    """Only accept pipeline records and artifacts referenced by those records."""
    allowed = {"", ".codex-checks/worktree-simulators.json",
               ".codex-checks/worktree-simulators.lock", ".codex-checks/pipeline/worktree.lock"}
    caches = set()
    for name in ignored:
        if not name:
            continue
        file = path / name
        if name.startswith(".deriveddata/"):
            cache = path.joinpath(*Path(name).parts[:2])
            if cache not in caches:
                info = cache / "info.plist"
                if info.resolve() != info or not info.is_file():
                    return False
                workspace = plistlib.loads(info.read_bytes()).get("WorkspacePath")
                if workspace != str(path / "DUNE/DUNE.xcodeproj"):
                    return False
                caches.add(cache)
            parts = Path(name).parts
            if (len(parts) < 3 or ".git" in parts or parts[2] not in {
                    "Build", "Logs", "TestResults", "info.plist", "ModuleCache.noindex",
                    "SDKExplicitPrecompiledModules", "CompilationCache.noindex", "SDKStatCaches.noindex"}):
                return False
            allowed.add(name)
            continue
        if file.resolve() != file or not stat.S_ISREG(file.lstat().st_mode) or file.stat().st_nlink != 1:
            return False
        if re.fullmatch(r"\.xcodebuild/[^/]+\.log\.result\.json", name):
            result = json.loads(file.read_text())
            log = name.removesuffix(".result.json")
            if (result.get("schema_version") == 1 and result.get("log_path") == str(path / log)
                    and result.get("status") in ("passed", "failed")):
                allowed.update((name, log, log + ".host.json"))
        match = re.fullmatch(r"\.codex-checks/pipeline/(check|phase)-([a-f0-9]{24})\.json", name)
        if not match:
            continue
        record = json.loads(file.read_text())
        kind, key = match.groups()
        identifier = record.get("id" if kind == "check" else "phase")
        if (record.get("schema_version") != 1 or record.get("worktree") != str(path)
                or not isinstance(identifier, str) or hashlib.sha256(identifier.encode()).hexdigest()[:24] != key):
            return False
        allowed.add(name)
        if kind == "check":
            attempts = record.get("attempts")
            if (not attempts or attempts[-1].get("status") not in ("success", "failed", "timeout", "interrupted")
                    or attempts[-1].get("pending_group_exit")):
                return False
            for attempt in attempts:
                log = attempt.get("log", "")
                if re.fullmatch(rf"check-{key}-[a-f0-9]{{32}}\.log", log):
                    relative = ".codex-checks/pipeline/" + log
                    if relative in ignored:
                        if hashlib.sha256((path / relative).read_bytes()).hexdigest() != attempt.get("log_hash"):
                            return False
                        allowed.add(relative)
                if any(arg in (".codex-checks/theme-ship/verify-existing.py",
                               str(path / ".codex-checks/theme-ship/verify-existing.py"))
                       for arg in attempt.get("command", [])):
                    allowed.add(".codex-checks/theme-ship/verify-existing.py")
        else:
            review = record.get("review", {})
            if (review.get("file") == ".codex-checks/theme-ship/review.md"
                    and review["file"] in ignored
                    and hashlib.sha256((path / review["file"]).read_bytes()).hexdigest() == review.get("hash")):
                allowed.add(review["file"])
    return set(ignored) <= allowed


def protected(root, item, caller, primary, head):
    path = Path(item["worktree"])
    if path.resolve() in (caller, primary):
        return "primary or invoking checkout"
    if "locked" in item or "prunable" in item or not path.is_dir() or path.is_symlink():
        return "locked, missing, prunable or symlink checkout"
    if git(path, "rev-parse", "HEAD").stdout.strip() != head:
        return "HEAD changed"
    if git(path, "symbolic-ref", "-q", "HEAD", check=False).stdout.strip() != item.get("branch", ""):
        return "checkout branch changed"
    git_dir = Path(git(path, "rev-parse", "--absolute-git-dir").stdout.strip())
    if any(git_dir.glob("*.lock")):
        return "Git operation lock"
    if git(path, "status", "--porcelain", "--untracked-files=all").stdout:
        return "uncommitted or untracked files"
    ignored = git(path, "ls-files", "--others", "--ignored", "--exclude-standard", "-z").stdout.split("\0")
    if not verification_files(path, ignored):
        return "unrecognized ignored files or unfinished verification"
    if not archived_owner(path, item["branch"].removeprefix("refs/heads/")):
        return "user session is active or archived ownership is unverified"
    if process_uses(path):
        return "active process uses checkout"
    return None


def cleanup_assets(root, path, apply):
    args = [sys.executable, str(SCRIPTS / "cleanup-worktree-deriveddata.py"), "--worktree", str(path)]
    # Explicit roots override the default, matching the existing ownership tool.
    roots = git(root, "config", "--get-all", "dune.cleanupDerivedDataRoot", check=False)
    if roots.returncode not in (0, 1):
        raise RuntimeError(roots.stderr.strip())
    for cache_root in roots.stdout.splitlines():
        args.extend(["--derived-data-root", cache_root])
    dry = run(args, timeout=30)
    for line in dry.stdout.splitlines():
        if not line.startswith("Preserved:"):
            print(line)
    if apply:
        deadline = [sys.executable, str(SCRIPTS / "lib/command-deadline.py"), "--seconds", "120", "--"]
        for command in ([sys.executable, str(SCRIPTS / "lib/worktree-simulator-registry.py"), "cleanup", str(path)],
                        args + ["--apply"]):
            result = run(deadline + command, timeout=130)
            for line in result.stdout.splitlines():
                if not line.startswith("Preserved:"):
                    print(line)


def remove_worktree(root, item, caller, primary, head, apply):
    path = Path(item["worktree"]).resolve()
    locks = load_helper("lib/simulator-test-lock.py")
    with ExitStack() as stack:
        lock_paths = [locks.worktree_lock_path(path)[0]]
        pipeline_lock = path / ".codex-checks/pipeline/worktree.lock"
        if pipeline_lock.exists():
            if pipeline_lock.resolve() != pipeline_lock:
                raise RuntimeError("Unsafe pipeline lock path")
            lock_paths.append(pipeline_lock)
        for lock_path in lock_paths:
            fd = locks.open_lock(lock_path)
            stack.callback(os.close, fd)
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        # Re-read both Git's worktree lock and live filesystem under runner locks.
        current = next((w for w in worktrees(root) if Path(w["worktree"]).resolve() == path), None)
        if current is None or current.get("branch") != item.get("branch"):
            raise RuntimeError("Worktree registration changed")
        reason = protected(root, current, caller, primary, head)
        if reason:
            raise RuntimeError(reason)
        cleanup_assets(root, path, apply)
        if apply:
            current = next(w for w in worktrees(root) if Path(w["worktree"]).resolve() == path)
            reason = protected(root, current, caller, primary, head)
            if reason:
                raise RuntimeError(reason)
            git(primary, "worktree", "remove", str(path))
            print(f"Removed worktree: {path}")


def cleanup(root, apply=False, target=None, connector=None):
    caller = Path(git(root, "rev-parse", "--show-toplevel").stdout.strip()).resolve()
    entries = worktrees(root)
    primary = Path(entries[0]["worktree"]).resolve()
    base = git(root, "rev-parse", "refs/remotes/origin/main^{commit}").stdout.strip()
    repo = repository(root)
    attached = {w["branch"]: w for w in entries if "branch" in w}
    if target is not None and not any(w["worktree"] == str(target) for w in attached.values()):
        raise ValueError("Target is not a registered branch checkout")
    if apply:
        remote = git(root, "ls-remote", "--symref", "origin", "HEAD", "refs/heads/main").stdout.splitlines()
        if remote != ["ref: refs/heads/main\tHEAD", f"{base}\tHEAD", f"{base}\trefs/heads/main"]:
            raise ValueError("origin/main is stale or is not the remote default branch")
    refs = git(root, "for-each-ref", "--format=%(refname) %(objectname)", "refs/heads").stdout.splitlines()
    removed = 0
    failures = 0
    for line in refs:
        ref, head = line.split()
        if ref == "refs/heads/main" or not ancestor(root, head, base):
            continue
        item = attached.get(ref)
        if target is not None and (not item or item["worktree"] != str(target)):
            continue
        if item and Path(item["worktree"]).resolve() in (caller, primary):
            continue
        try:
            if connector is not None and connector.get("head") != ref.removeprefix("refs/heads/"):
                raise ValueError("Connector branch mismatch")
            pr = merged_pr(root, repo, head, base, connector)
            if pr is None:
                print(f"Preserved: {ref} (no merged PR proof)")
                continue
            print(f"Candidate: {ref} (PR #{pr}, {head[:12]})")
            if item:
                remove_worktree(root, item, caller, primary, head, apply)
            if apply:
                if not archived_owner(None, ref.removeprefix("refs/heads/")):
                    raise RuntimeError("Active user session on branch")
                if any(w.get("branch") == ref for w in worktrees(root)):
                    raise RuntimeError("Branch is now checked out")
                # Compare-and-delete prevents deleting a branch that advanced after inspection.
                git(primary, "update-ref", "-d", ref, head)
                print(f"Deleted branch: {ref.removeprefix('refs/heads/')}")
                removed += 1
                config = git(primary, "config", "--remove-section", "branch." + ref.removeprefix("refs/heads/"), check=False)
                if config.returncode not in (0, 128):
                    raise RuntimeError("Branch removed but tracking config could not be cleaned")
        except (OSError, ValueError, RuntimeError, sqlite3.Error, subprocess.SubprocessError,
                StopIteration, AttributeError, TypeError, KeyError) as error:
            failures += 1
            detail = getattr(error, "stderr", None) or str(error)
            print(f"Preserved: {ref} ({detail.strip()})", file=sys.stderr)
    print(f"{'Cleanup' if apply else 'Dry run'}: {removed} local branches deleted; {failures} deferred.")
    return 1 if failures else 0


def install(root):
    common = Path(git(root, "rev-parse", "--path-format=absolute", "--git-common-dir").stdout.strip())
    hooks = common / "hooks"
    configured = git(root, "config", "--path", "--get", "core.hooksPath", check=False).stdout.strip()
    if configured and Path(configured).resolve() != hooks:
        raise ValueError(f"Custom core.hooksPath is protected: {configured}")
    hooks.mkdir(exist_ok=True)
    target = hooks / "reference-transaction"
    if target.is_symlink() or (target.exists() and MARKER not in target.read_text()):
        raise ValueError(f"Existing hook is protected: {target}")
    digest = hashlib.sha256()
    for relative in BUNDLE_FILES:
        digest.update(relative.encode())
        digest.update((SCRIPTS / relative).read_bytes())
    bundle = common / "dune-merge-cleanup" / digest.hexdigest()[:16]
    bundle.mkdir(parents=True, exist_ok=True)
    for relative in BUNDLE_FILES:
        destination = bundle / relative
        destination.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(SCRIPTS / relative, destination)
    text = (f"#!/bin/sh\n{MARKER}\nexec {shlex.quote(sys.executable)} "
            f"{shlex.quote(str(bundle / 'cleanup-merged-worktrees.py'))} --hook \"$@\"\n")
    fd, temporary = tempfile.mkstemp(prefix=".reference-transaction-", dir=hooks)
    try:
        with os.fdopen(fd, "w") as output:
            output.write(text)
        os.chmod(temporary, 0o700)
        os.replace(temporary, target)
    finally:
        if Path(temporary).exists():
            Path(temporary).unlink()
    git(root, "config", "dune.autoCleanupMerged", "true")
    print(f"Installed and enabled: {target}")


def hook(state):
    if state != "committed" or os.environ.get("DUNE_AUTO_CLEANUP_RUNNING") == "1":
        return
    changes = [line.split() for line in sys.stdin.read().splitlines()]
    if not any(len(row) == 3 and row[0] != row[1] and set(row[1]) != {"0"}
               and row[2] in ("refs/heads/main", "refs/remotes/origin/main") for row in changes):
        return
    root = Path.cwd()
    if git(root, "config", "--bool", "dune.autoCleanupMerged", check=False).stdout.strip() != "true":
        return
    common = Path(git(root, "rev-parse", "--path-format=absolute", "--git-common-dir").stdout.strip())
    locks = load_helper("lib/simulator-test-lock.py")
    fd = locks.open_lock(common / "dune-merge-cleanup.lock")
    try:
        try:
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return
        log_fd = os.open(common / "dune-merge-cleanup.log", os.O_WRONLY | os.O_CREAT | os.O_APPEND | os.O_NOFOLLOW, 0o600)
        with os.fdopen(log_fd, "a", buffering=1) as log, redirect_stdout(log), redirect_stderr(log):
            print(f"\nReference update: {changes}")
            # An idle Codex chat can own a clean checkout without a process or
            # open file. Git cannot prove that chat has released its worktree.
            print("Automatic cleanup is audit-only: chat ownership is unverified.")
            cleanup(root, apply=False)
    finally:
        os.close(fd)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--install", action="store_true", help="Install and enable the shared local hook")
    group.add_argument("--apply", action="store_true", help="Delete verified merged local branches/worktrees")
    group.add_argument("--hook", metavar="STATE", help=argparse.SUPPRESS)
    parser.add_argument("--worktree", type=Path, help="Limit cleanup to this absolute linked checkout")
    parser.add_argument("--connector-pr", action="store_true", help="Read verified GitHub fetch_pr pull_request JSON from stdin")
    args = parser.parse_args()
    if args.connector_pr and not args.worktree:
        parser.error("--connector-pr requires --worktree")
    if args.worktree and not args.worktree.is_absolute():
        parser.error("--worktree requires an absolute path")
    try:
        if args.hook is not None:
            hook(args.hook)
        elif args.install:
            install(Path.cwd())
        else:
            return cleanup(Path.cwd(), args.apply, args.worktree, json.load(sys.stdin) if args.connector_pr else None)
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as error:
        detail = getattr(error, "stderr", None) or str(error)
        print(f"Merged-worktree cleanup: {detail.strip()}", file=sys.stderr)
        # Cleanup can never change the outcome of an already committed Git update.
        return 0 if args.hook is not None else 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
