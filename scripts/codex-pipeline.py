#!/usr/bin/env python3
"""Record explicit pipeline checks, phase evidence, and document reads.

Examples:
  python3 scripts/codex-pipeline.py run unit --context ios --scope tests -- python3 -m unittest
  python3 scripts/codex-pipeline.py check unit --context ios --scope tests -- python3 -m unittest
  python3 scripts/codex-pipeline.py phase Review passed --review-file review.md --source agent --context diff --scope review
  python3 scripts/codex-pipeline.py doc remember .codex/skill-compat.md
  python3 scripts/codex-pipeline.py report
"""

import argparse
import fcntl
import hashlib
import importlib.util
import json
import math
import os
import re
from pathlib import Path
import signal
import subprocess
import sys
import time
import uuid


sys.dont_write_bytecode = True
SPEC = importlib.util.spec_from_file_location("codex_check", Path(__file__).with_name("codex-check.py"))
CHECK = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(CHECK)
STATE_DIR = Path(CHECK.STORE) / "pipeline"
CHECK_STATUSES = ("running", "success", "failed", "interrupted", "timeout")


def safe_path(path, directory=False):
    for part in (path, *path.parents):
        if part.is_symlink():
            raise ValueError(f"symlink rejected: {part}")
    if path.exists() and (not path.is_dir() if directory else not path.is_file()):
        raise ValueError(f"unexpected path type: {path}")
    return path


def store_for(root):
    store = safe_path(root / STATE_DIR, directory=True)
    store.mkdir(parents=True, exist_ok=True)
    return store


def key_for(value):
    return hashlib.sha256(value.encode()).hexdigest()[:24]


def read_json(path, default):
    safe_path(path)
    if not path.exists():
        return default
    value = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(value, dict):
        raise ValueError(f"invalid state: {path}")
    return value


def write_json(path, value):
    safe_path(path)
    safe_path(path.with_suffix(".tmp"))
    # The imported receipt writer provides the same atomic replace as codex-check.
    CHECK.write_receipt(path, value)


def lock_store(store, exclusive):
    lock_path = safe_path(store / "worktree.lock")
    lock = lock_path.open("a+b")
    try:
        fcntl.flock(lock, (fcntl.LOCK_EX if exclusive else fcntl.LOCK_SH) | fcntl.LOCK_NB)
    except BlockingIOError:
        lock.close()
        raise ValueError("pipeline operation already running")
    return lock


def stop_group(process):
    try:
        os.killpg(process.pid, signal.SIGTERM)
    except ProcessLookupError:
        pass
    except PermissionError:
        if process.poll() is None:
            process.terminate()
    time.sleep(0.1)
    try:
        os.killpg(process.pid, signal.SIGKILL)
    except (ProcessLookupError, PermissionError):
        if process.poll() is None:
            process.kill()
    process.wait()


def group_alive(pgid):
    if not isinstance(pgid, int) or pgid <= 0:
        raise ValueError("running check lacks a recorded process group")
    try:
        os.killpg(pgid, 0)
    except ProcessLookupError:
        return False
    except PermissionError:
        return True
    return True


def unresolved_runs(store):
    for path in store.glob("check-*.json"):
        try:
            record = read_json(path, {})
            last = latest_check_attempt(record)
        except (ValueError, OSError) as error:
            raise ValueError(f"{path.name}: {error}") from error
        if last.get("pending_group_exit"):
            if group_alive(last.get("child_pgid")):
                raise ValueError(f"completed check still has a live process group: {record.get('id')}")
            del last["pending_group_exit"]
            write_json(path, record)
        if last.get("status") == "running":
            if group_alive(last.get("child_pgid")):
                raise ValueError(f"running check still has a live process group: {record.get('id')}")
            raise ValueError(f"unfinished check requires recover: {record.get('id')}")


def cached_fingerprint(root, content_only, cache):
    key = ("fingerprint", content_only)
    if cache is not None and key in cache:
        value = cache[key]
        if isinstance(value, subprocess.SubprocessError):
            raise value.with_traceback(None)
        return value
    try:
        value = CHECK.fingerprint(root, content_only)
    except subprocess.SubprocessError as error:
        if cache is not None:
            cache[key] = error
        raise
    if cache is not None:
        cache[key] = value
    return value


def cached_file_hash(path, cache):
    key = ("file", str(path))
    if cache is not None and key in cache:
        return cache[key]
    value = CHECK.file_hash(path)
    if cache is not None:
        cache[key] = value
    return value


def latest_check_attempt(record):
    attempts = record.get("attempts")
    if not isinstance(attempts, list) or not attempts:
        raise ValueError("invalid check attempt history")
    for attempt in attempts:
        if not isinstance(attempt, dict):
            raise ValueError("invalid check attempt history")
        if attempt.get("status") not in CHECK_STATUSES:
            raise ValueError("invalid check status")
    return attempts[-1]


def check_record(root, store, name, context, scope, command, content_only, cache=None):
    record = read_json(store / f"check-{key_for(name)}.json", {})
    if record.get("id") != name:
        raise ValueError("no named check evidence")
    last = latest_check_attempt(record)
    if last.get("status") != "success":
        raise ValueError("last check did not succeed")
    audited_deferrals(root, store, record)
    if (last.get("context"), last.get("scope"), last.get("command"), last.get("content_only")) != (context, scope, command, content_only):
        raise ValueError("check inputs changed")
    log = safe_path(store / last["log"])
    if log.parent != store or not log.name.startswith(f"check-{key_for(name)}-") or log.suffix != ".log" or not log.exists():
        raise ValueError("check log missing")
    if cached_file_hash(log, cache) != last.get("log_hash"):
        raise ValueError("check log changed")
    if last.get("before") != last.get("after") or last.get("after") != cached_fingerprint(root, content_only, cache):
        raise ValueError("check fingerprint stale")
    retry = last.get("retry_evidence")
    if retry and cached_file_hash(document_path(root, retry["file"]), cache) != retry["hash"]:
        raise ValueError("retry evidence changed")
    return last


# Reviewed pre-lock source closures, including all shell sources and watchdog.
# These are content/mode hashes, not attestations of a historical execution.
LOCK_SOURCES = (
    "scripts/test-ui.sh", "scripts/lib/regen-project.sh", "scripts/lib/simulator-boot.sh",
    "scripts/lib/simulator-worktree.sh", "scripts/lib/xcodebuild-resources.sh",
    "scripts/lib/command-deadline.py", "scripts/lib/simulator-test-lock.py",
)
PARALLEL_LOCK_SOURCE_PROFILES = {
    "546636ba4a6dcddba123a69a066b19e685145d6f2962816953daa328ccee831b",
    "9b3af5d3f838cde508b3b1a553709c71310565f222506254fd90ea7af48e1f68",  # simulator inventory validation before clone
    "d634da3aa27512cc079d48538abcec27ec933f89c380bbe384127e97893f85bf",  # dedicated simulator guard after lock acquisition
    "fd4a556a703941688f5e37b1bbffc4b0bde0568485c7dc3a75a1eff2e769fe21",  # a4177f4cc: scheme normalization and signing after lock acquisition
}
LOCK_SOURCE_PROFILES = {
    "90cbfa3a0ddf8cbd59be62a6f6483251e6f0a2830df5d27ca76563a0b98552dd",  # a9d4cecc
    "9fd7c67ef0bee58702eb920ee49621730fc6fda7a7a65f7c13dc792260b8ea21",  # 9a21f364
    "b2a492da95cf22e2225e8292778744586c33fa8a474960762e3b537b202b8ce1",  # 71aee203a
    "ab12e7d1217fc13d7c5d3094c09e7fb3fea2b9a1a75352a0cd014ac77e17e264",  # command-deadline blob f86da97f5
    "45f78924052a24ed88bf50423262a5c49e3d8a02078f92a894aaf83fdbc7107e",  # iOS UI runner streaming log status
    "3b469a90c1f102b5463d55d6fa9508e4e9d48a76a61f813dbb611b0e5afb784e",  # iOS UI runner option values
    "24f80ed5489daa89bb7abd8b0a7c4f2f67aacaf259b89cbe32a4462f815784c7",  # simulator boot confirmation
    "278af38d045b16bbd1185ec6ca4459c02f318c2a353ef2ef90c1718af39aab17",  # reviewed UI runner at 2b046fcc3 and deadline diagnostics at ba9cf213e
    *PARALLEL_LOCK_SOURCE_PROFILES,
}


def object_hash(value):
    return hashlib.sha256(json.dumps(value, sort_keys=True, separators=(",", ":")).encode()).hexdigest()


def lock_source_profile(root, revision=None):
    entries = {}
    if revision is not None:
        if not isinstance(revision, str) or not re.fullmatch(r"[0-9a-f]{40}", revision):
            raise ValueError("lock audit requires a full source commit")
        if CHECK.git(root, "rev-parse", f"{revision}^{{commit}}").decode().strip() != revision:
            raise ValueError("lock audit source is not a commit")
        tree = CHECK.git(root, "ls-tree", revision, "--", *LOCK_SOURCES).decode().splitlines()
        modes = {line.split("\t", 1)[1]: line.split()[0] for line in tree}
    for name in LOCK_SOURCES:
        if revision is None:
            path = safe_path(root / name)
            entries[name] = None if not path.exists() else {
                "mode": "100755" if path.stat().st_mode & 0o111 else "100644",
                "sha256": CHECK.file_hash(path),
            }
        else:
            mode = modes.get(name)
            if mode is not None and mode not in ("100644", "100755"):
                raise ValueError("lock audit source is not a regular file")
            entries[name] = None if mode is None else {
                "mode": mode,
                "sha256": hashlib.sha256(CHECK.git(root, "show", f"{revision}:{name}")).hexdigest(),
            }
    profile = object_hash(entries)
    if profile not in LOCK_SOURCE_PROFILES:
        raise ValueError("unreviewed simulator runner source closure")
    return profile


def validate_lock_command(root, command):
    # No shell, env wrapper, alternate runner, dry-run, or cleanup invocation.
    if not isinstance(command, list) or not command or command[0] != "scripts/test-ui.sh":
        raise ValueError("lock deferral requires direct scripts/test-ui.sh invocation")
    safe_path(root / command[0])
    switches = {"--no-regen", "--stream-log", "--no-stream-log", "--smoke"}
    values = {"--log-file", "--skip-testing", "--only-testing", "--test-plan", "--simulator-udid"}
    index = 1
    while index < len(command):
        option = command[index]
        if option in switches:
            index += 1
        elif (option in values and index + 1 < len(command)
              and isinstance(command[index + 1], str) and command[index + 1]
              and not command[index + 1].startswith("--")):
            if option == "--simulator-udid" and not re.fullmatch(r"[0-9a-fA-F]{8}(?:-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}", command[index + 1]):
                raise ValueError("invalid simulator UUID in audited command")
            index += 2
        else:
            raise ValueError("unsupported arguments in audited runner invocation")


def validate_lock_deferral(root, store, record, entry):
    if record.get("worktree") != str(root):
        raise ValueError("lock audit worktree mismatch")
    attempts = record["attempts"]
    if not isinstance(attempts, list) or any(not isinstance(attempt, dict) for attempt in attempts):
        raise ValueError("invalid check attempt history")
    matches = [attempt for attempt in attempts if attempt.get("log") == entry.get("log")]
    if len(matches) != 1:
        raise ValueError("lock audit attempt missing or ambiguous")
    attempt = matches[0]
    if object_hash(attempt) != entry.get("attempt_hash"):
        raise ValueError("lock audit attempt changed")
    if attempt.get("status") != "failed" or type(attempt.get("exit_code")) is not int or attempt["exit_code"] != 2:
        raise ValueError("lock deferral requires failed exit 2")
    for before, after in (("before", "after"), ("before_content", "after_content")):
        if not re.fullmatch(r"[0-9a-f]{64}", attempt.get(before, "")) or attempt[before] != attempt.get(after):
            raise ValueError("lock deferral requires unchanged execution fingerprints")
    if attempt.get("reason"):
        raise ValueError("lock attempt has an additional failure reason")
    validate_lock_command(root, attempt.get("command"))
    log = safe_path(store / entry["log"])
    if log.parent != store or not re.fullmatch(rf"check-{key_for(record['id'])}-[0-9a-f]{{32}}\.log", log.name):
        raise ValueError("invalid lock attempt log path")
    if not log.is_file() or CHECK.file_hash(log) != attempt.get("log_hash"):
        raise ValueError("lock attempt log missing or changed")
    busy = re.fullmatch(rb"Simulator test lock: (repository|worktree|parallel slot) simulator test lock remained busy for (?:0|[1-9][0-9]*)(?:\.[0-9]+)?s\n", log.read_bytes())
    if not busy:
        raise ValueError("lock attempt is not an exclusive pre-start busy message")
    audit_path = document_path(root, entry["audit"]["file"])
    if CHECK.file_hash(audit_path) != entry["audit"]["hash"]:
        raise ValueError("lock audit changed")
    audit = read_json(audit_path, {})
    expected = {"schema_version": 1, "check_id": record["id"], "worktree": str(root),
                "attempt_log": entry["log"], "attempt_hash": entry["attempt_hash"]}
    if any(audit.get(key) != value for key, value in expected.items()):
        raise ValueError("lock audit identity mismatch")
    provenance = audit.get("provenance", {})
    if not isinstance(provenance, dict) or provenance.get("kind") != "operator-attested" or not all(
        isinstance(provenance.get(key), str) and provenance[key].strip()
        for key in ("reviewer", "source", "environment")
    ):
        raise ValueError("historical source and environment require explicit operator attestation")
    evidence = audit.get("evidence")
    if not isinstance(evidence, list) or not evidence:
        raise ValueError("lock audit requires provenance evidence files")
    for item in evidence:
        if CHECK.file_hash(document_path(root, item["file"])) != item["hash"]:
            raise ValueError("lock audit provenance evidence changed")
    if not isinstance(audit.get("source_revision"), str):
        raise ValueError("lock audit source commit missing")
    source_profile = lock_source_profile(root, audit["source_revision"])
    if busy[1] == b"parallel slot" and source_profile not in PARALLEL_LOCK_SOURCE_PROFILES:
        raise ValueError("lock source predates the parallel slot pool")
    lock_source_profile(root)
    return attempt


def audited_deferrals(root, store, record):
    entries = record.get("lock_deferrals", [])
    if not isinstance(entries, list) or any(not isinstance(entry, dict) for entry in entries):
        raise ValueError("invalid lock deferral history")
    logs = set()
    for entry in entries:
        attempt = validate_lock_deferral(root, store, record, entry)
        if attempt["log"] in logs:
            raise ValueError("duplicate lock deferral")
        logs.add(attempt["log"])
    return logs


def defer_lock(root, store, args):
    unresolved_runs(store)
    path = store / f"check-{key_for(args.id)}.json"
    record = read_json(path, {})
    if record.get("id") != args.id or not record.get("attempts"):
        raise ValueError("no check to audit")
    audit_path = document_path(root, args.audit_file)
    audit = read_json(audit_path, {})
    entry = {"log": audit.get("attempt_log"), "attempt_hash": audit.get("attempt_hash"),
             "audit": {"file": str(audit_path.relative_to(root)), "hash": CHECK.file_hash(audit_path)},
             "recorded": time.time()}
    logs = audited_deferrals(root, store, record)
    validate_lock_deferral(root, store, record, entry)
    if entry["log"] in logs:
        raise ValueError("lock deferral already recorded")
    record.setdefault("lock_deferrals", []).append(entry)
    write_json(path, record)
    print(f"deferred (operator-attested; not test success): {args.id}; original attempt unchanged")
    return 1


def lock_status_path(store, check_id, log_name):
    if not re.fullmatch(rf"check-{key_for(check_id)}-[0-9a-f]{{32}}\.log", log_name):
        raise ValueError("invalid check log name")
    return safe_path(store / f"lock-{Path(log_name).stem}.json")


def follow_check(store, check_id, timeout, attempt_log=None):
    path = store / f"check-{key_for(check_id)}.json"
    record = read_json(path, {})
    if record.get("id") != check_id:
        raise ValueError("no named check to follow")
    log_name = attempt_log if attempt_log is not None else latest_check_attempt(record)["log"]
    lock_status = lock_status_path(store, check_id, log_name)
    deadline = time.monotonic() + timeout
    previous = None
    while True:
        record = read_json(path, {})
        if record.get("id") != check_id:
            raise ValueError("check history disappeared while following")
        attempt = next((a for a in record["attempts"] if a.get("log") == log_name), None)
        if attempt is None or attempt.get("status") not in CHECK_STATUSES:
            raise ValueError("check attempt disappeared or is invalid")
        lock = read_json(lock_status, {})
        state = {"id": check_id, "log": log_name, "status": attempt["status"]}
        if lock:
            state["simulator_lock"] = lock
        if attempt["status"] != "running":
            state.update(exit_code=attempt.get("exit_code"), reason=attempt.get("reason"))
        if state != previous:
            print(json.dumps(state, sort_keys=True), flush=True)
            previous = state
        if attempt["status"] != "running":
            return 0 if attempt["status"] == "success" else 1
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            print(f"follow deadline reached; check may still be running: {check_id}", file=sys.stderr)
            return 124
        time.sleep(min(1, remaining))


def run_check(root, store, args):
    unresolved_runs(store)
    path = store / f"check-{key_for(args.id)}.json"
    record = read_json(path, {"schema_version": 1, "worktree": str(root),
                              "id": args.id, "attempts": []})
    if record.get("id") != args.id or not isinstance(record.get("attempts"), list):
        raise ValueError("invalid check history")
    attempts = record["attempts"]
    deferred_logs = audited_deferrals(root, store, record)
    if deferred_logs:
        validate_lock_command(root, args.command)
    real_failures = []
    for prior in reversed(attempts):
        if prior["status"] == "success":
            break
        if prior.get("log") not in deferred_logs:
            real_failures.append(prior)
    if attempts:
        last = attempts[-1]
        if last["status"] == "running":
            raise ValueError("previous run is incomplete; inspect it before continuing")
        if last["status"] == "success":
            try:
                check_record(root, store, args.id, args.context, args.scope, args.command, args.content_only)
            except ValueError:
                pass
            else:
                raise ValueError("successful evidence already valid; reuse it")
        elif real_failures:
            last_failure = real_failures[0]
            if len(real_failures) >= 2:
                raise ValueError("retry limit reached for this check ID")
            if not args.retry_cause or not args.remediation or not args.retry_evidence:
                raise ValueError("retry requires --retry-cause, --remediation, and --retry-evidence")
            current_content = CHECK.fingerprint(root, True)
            if current_content == last_failure.get("after_content") and args.context == last_failure.get("context"):
                raise ValueError("retry requires changed content or context")
            if "after_content" not in last_failure and args.context == last_failure.get("context"):
                raise ValueError("older failure lacks content change evidence; change context explicitly")
    elif args.retry_cause or args.remediation or args.retry_evidence:
        raise ValueError("retry evidence is only valid after failure")

    log_name = f"check-{key_for(args.id)}-{uuid.uuid4().hex}.log"
    log_path = safe_path(store / log_name)
    before = CHECK.fingerprint(root, args.content_only)
    before_content = before if args.content_only else CHECK.fingerprint(root, True)
    attempt = {"status": "running", "command": args.command, "context": args.context,
               "scope": args.scope, "content_only": args.content_only, "before": before,
               "before_content": before_content,
               "log": log_name, "started": time.time()}
    if args.retry_cause:
        evidence = document_path(root, args.retry_evidence)
        attempt.update(retry_cause=args.retry_cause, remediation=args.remediation,
                       retry_evidence={"file": str(evidence.relative_to(root)),
                                       "hash": CHECK.file_hash(evidence)})
    attempts.append(attempt)
    write_json(path, record)
    process = None
    previous = {}

    def interrupt(signum, _frame):
        raise KeyboardInterrupt(f"signal {signum}")

    try:
        for sig in (signal.SIGINT, signal.SIGTERM):
            previous[sig] = signal.signal(sig, interrupt)
        print(f"started: {args.id}; log: {log_name}", flush=True)
        with log_path.open("wb") as log:
            try:
                env = {**os.environ, "DUNE_SIM_TEST_LOCK_STATUS_FILE":
                       str(lock_status_path(store, args.id, log_name))}
                process = subprocess.Popen(args.command, cwd=root, stdout=log,
                                           stderr=subprocess.STDOUT, start_new_session=True, env=env)
            except OSError as error:
                status, exit_code = "failed", None
                attempt["reason"] = f"Could not start verification command: {error}"
                log.write((attempt["reason"] + "\n").encode("utf-8", errors="backslashreplace"))
            else:
                attempt.update(child_pid=process.pid, child_pgid=process.pid)
                write_json(path, record)
                try:
                    exit_code = process.wait(timeout=args.timeout)
                    status = "success" if exit_code == 0 else "failed"
                except subprocess.TimeoutExpired:
                    status, exit_code = "timeout", None
                except KeyboardInterrupt:
                    status, exit_code = "interrupted", None
                if status in ("timeout", "interrupted"):
                    stop_group(process)
                elif group_alive(process.pid):
                    # The leader has been reaped and the numeric group ID may
                    # have been reused. Check liveness without terminating it.
                    status = "failed"
                    attempt["pending_group_exit"] = True
                    attempt["reason"] = (
                        "Verification command exited while its process group was still active. "
                        "Wait for background children before exiting."
                    )
                    log.write(("\n" + attempt["reason"] + "\n").encode("utf-8"))
        after = CHECK.fingerprint(root, args.content_only)
        after_content = after if args.content_only else CHECK.fingerprint(root, True)
        if after != before:
            if status == "success":
                status = "failed"
            change_reason = "worktree changed during command"
            if "reason" in attempt:
                change_reason = f"{attempt['reason']} ({change_reason})"
            attempt["reason"] = change_reason
        attempt.update(status=status, exit_code=exit_code, after=after,
                       after_content=after_content,
                       log_hash=CHECK.file_hash(log_path), ended=time.time())
    except (OSError, ValueError) as error:
        attempt.update(status="failed", reason=str(error), ended=time.time())
        if process is not None and process.returncode is None:
            stop_group(process)
    finally:
        for sig, handler in previous.items():
            signal.signal(sig, handler)
        write_json(path, record)
    if attempt["status"] == "success" and not record.get("lock_deferrals"):
        for prior in attempts[:-1]:
            if prior["status"] != "success":
                continue
            if not prior.get("log_pruned"):
                old_log = safe_path(store / prior["log"])
                if old_log.parent == store and old_log.name.startswith(f"check-{key_for(args.id)}-") and old_log.suffix == ".log":
                    old_log.unlink(missing_ok=True)
                    prior["log_pruned"] = True
            if "command" in prior:
                prior["command_hash"] = hashlib.sha256(
                    json.dumps(prior.pop("command"), separators=(",", ":")).encode()
                ).hexdigest()
        write_json(path, record)
    print(f"{attempt['status']}: {args.id}; log: {log_path}")
    if attempt["status"] != "success":
        if log_path.exists():
            with log_path.open("rb") as log:
                log.seek(max(0, log_path.stat().st_size - 2048))
                print(log.read().decode(errors="replace"), file=sys.stderr)
        return 1
    return 0


def document_path(root, value):
    path = root / value
    if path.resolve().is_relative_to(root) is False:
        raise ValueError("document must be within worktree")
    safe_path(path)
    if not path.is_file():
        raise ValueError("document missing")
    return path


def phase_status(root, store, record, cache=None):
    status = record["status"]
    if status == "skipped":
        if cached_fingerprint(root, record["content_only"], cache) != record["fingerprint"]:
            raise ValueError("skip decision stale")
    if status == "passed":
        if "evidence" in record:
            evidence = record["evidence"]
            last = check_record(root, store, evidence["id"], evidence["context"], evidence["scope"],
                                evidence["command"], evidence["content_only"], cache)
            if "log" in evidence:
                if evidence["log"] != last["log"]:
                    raise ValueError("phase check receipt changed")
            else:
                # Older phase records can only establish the order of the two writes.
                ended, recorded = last.get("ended"), record.get("recorded")
                if (not isinstance(ended, (int, float)) or not isinstance(recorded, (int, float))
                        or not -math.inf < ended <= recorded < math.inf):
                    raise ValueError("phase check receipt changed or its order is unknown")
        elif "review" in record:
            review = record["review"]
            if cached_file_hash(document_path(root, review["file"]), cache) != review["hash"]:
                raise ValueError("review evidence changed")
            if cached_fingerprint(root, review["content_only"], cache) != review["fingerprint"]:
                raise ValueError("review evidence stale")
        else:
            raise ValueError("passed phase lacks evidence")
    return record


def check_summary(root, store, record, cache):
    last = latest_check_attempt(record)
    item = {"id": record["id"], "status": last["status"],
            "attempts": len(record["attempts"]), "log": last["log"]}
    if record.get("lock_deferrals"):
        try:
            logs = audited_deferrals(root, store, record)
            if item["log"] in logs:
                item.update(status="deferred", original_status=last["status"],
                            provenance="operator-attested", test_success=False)
        except (ValueError, OSError, KeyError, TypeError) as error:
            item.update(status="invalid-audit", reason=str(error))
    if item["status"] == "success":
        try:
            check_record(root, store, item["id"], last["context"], last["scope"],
                         last["command"], last["content_only"], cache)
        except (ValueError, OSError) as error:
            item.update(status="stale", reason=str(error))
    return item


def phase_summary(root, store, record, cache):
    if record["status"] not in ("passed", "skipped", "failed"):
        raise ValueError("invalid phase status")
    try:
        return phase_status(root, store, record, cache)
    except (ValueError, OSError) as error:
        return dict(record, status="stale", reason=str(error))


def report_state(root, store, ident):
    result = {"checks": [], "phases": []}
    invalid_receipts = []
    cache = {}
    for prefix, id_field, entries, summarize in (
        ("check", "id", result["checks"], check_summary),
        ("phase", "phase", result["phases"], phase_summary),
    ):
        pattern = f"{prefix}-{key_for(ident)}.json" if ident is not None else f"{prefix}-*.json"
        for path in sorted(store.glob(pattern)):
            try:
                record = read_json(path, {})
                receipt_id = record[id_field]
                if not isinstance(receipt_id, str) or path.name != f"{prefix}-{key_for(receipt_id)}.json":
                    raise ValueError("receipt identifier does not match filename")
                entries.append(summarize(root, store, record, cache))
            except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError) as error:
                invalid_receipts.append({"file": path.name, "reason": str(error)})
    if invalid_receipts:
        result["invalid_receipts"] = invalid_receipts
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="action", required=True)
    for action in ("run", "check"):
        item = sub.add_parser(action)
        item.add_argument("id")
        item.add_argument("--context", required=True)
        item.add_argument("--scope", required=True)
        item.add_argument("--content-only", action="store_true")
        if action == "run":
            item.add_argument("--timeout", type=float)
            item.add_argument("--retry-cause")
            item.add_argument("--remediation")
            item.add_argument("--retry-evidence")
    item = sub.add_parser("phase")
    item.add_argument("name")
    item.add_argument("status", choices=("passed", "skipped", "failed"))
    item.add_argument("--evidence")
    item.add_argument("--review-file")
    item.add_argument("--source")
    item.add_argument("--context")
    item.add_argument("--scope")
    item.add_argument("--content-only", action="store_true")
    item.add_argument("--reason")
    item = sub.add_parser("defer-lock")
    item.add_argument("id")
    item.add_argument("--audit-file", required=True)
    item = sub.add_parser("recover")
    item.add_argument("id")
    item.add_argument("--reason", required=True)
    sub.add_parser("report")
    item = sub.add_parser("status")
    item.add_argument("id", nargs="?")
    item = sub.add_parser("follow")
    item.add_argument("id")
    item.add_argument("--attempt", metavar="LOG", help="follow this exact log name from run")
    item.add_argument("--timeout", type=float, default=1200)
    item = sub.add_parser("doc")
    item.add_argument("operation", choices=("remember", "check"))
    item.add_argument("paths", nargs="+")
    raw = sys.argv[1:]
    if raw[:1] in (["run"], ["check"]):
        if "--" not in raw:
            parser.error("command required after --")
        divider = raw.index("--")
        args = parser.parse_args(raw[:divider])
        args.command = raw[divider + 1:]
    else:
        args = parser.parse_args(raw)
    try:
        root = CHECK.repo_root()
        store = store_for(root)
        if args.action == "follow":
            if not math.isfinite(args.timeout) or args.timeout <= 0:
                raise ValueError("follow timeout must be positive and finite")
            # Read atomically replaced progress while run holds the store lock.
            return follow_check(store, args.id, args.timeout, args.attempt)
        with lock_store(store, exclusive=args.action in ("run", "phase", "recover", "defer-lock") or
                        (args.action == "doc" and args.operation == "remember")):
            if args.action in ("run", "check"):
                if not args.command:
                    raise ValueError("command required after --")
                if args.action == "run":
                    timeout = args.timeout
                    if timeout is not None and (not math.isfinite(timeout) or timeout <= 0):
                        raise ValueError("timeout must be positive and finite")
                    return run_check(root, store, args)
                check_record(root, store, args.id, args.context, args.scope, args.command, args.content_only)
                print(f"valid: {args.id}")
            elif args.action == "doc":
                documents = {}
                for value in args.paths:
                    path = document_path(root, value)
                    relative = str(path.relative_to(root))
                    if relative not in documents:
                        state = store / f"doc-{key_for(relative)}.json"
                        documents[relative] = (state, CHECK.file_hash(path))
                if args.operation == "remember":
                    for relative, (state, digest) in documents.items():
                        write_json(state, {"file": relative, "hash": digest, "recorded": time.time()})
                    if len(documents) == 1:
                        print(f"document hash recorded: {args.paths[0]} {next(iter(documents.values()))[1]}")
                    else:
                        print(f"document hashes recorded: {len(documents)}")
                else:
                    stale = [relative for relative, (state, digest) in documents.items()
                             if read_json(state, {}).get("hash") != digest]
                    if stale:
                        raise ValueError("document changed or was not recorded: " + ", ".join(stale))
                    if len(documents) == 1:
                        print(f"document hash current: {args.paths[0]}")
                    else:
                        print(f"document hashes current: {len(documents)}")
            elif args.action == "phase":
                record = {"schema_version": 1, "worktree": str(root),
                          "phase": args.name, "status": args.status, "recorded": time.time()}
                if args.status == "passed":
                    if args.evidence and args.review_file or not (args.evidence or args.review_file):
                        raise ValueError("passed phase requires exactly one evidence source")
                    if args.evidence:
                        evidence = read_json(store / f"check-{key_for(args.evidence)}.json", {})
                        last = evidence.get("attempts", [])[-1]
                        check_record(root, store, args.evidence, last["context"], last["scope"],
                                     last["command"], last["content_only"])
                        record["evidence"] = {"id": args.evidence, "context": last["context"],
                                              "scope": last["scope"], "command": last["command"],
                                              "content_only": last["content_only"], "log": last["log"]}
                    else:
                        if not all((args.source, args.context, args.scope)):
                            raise ValueError("review requires source, context, and scope")
                        review = document_path(root, args.review_file)
                        record["review"] = {"file": str(review.relative_to(root)),
                                            "hash": CHECK.file_hash(review), "source": args.source,
                                            "context": args.context, "scope": args.scope,
                                            "content_only": args.content_only,
                                            "fingerprint": CHECK.fingerprint(root, args.content_only)}
                else:
                    if not args.reason:
                        raise ValueError("skipped/failed phase requires --reason")
                    record["reason"] = args.reason
                    if args.status == "skipped":
                        record["fingerprint"] = CHECK.fingerprint(root, args.content_only)
                        record["content_only"] = args.content_only
                write_json(store / f"phase-{key_for(args.name)}.json", record)
                print(f"phase {args.name}: {args.status}")
            elif args.action == "defer-lock":
                return defer_lock(root, store, args)
            elif args.action == "recover":
                path = store / f"check-{key_for(args.id)}.json"
                record = read_json(path, {})
                if record.get("id") != args.id or not record.get("attempts"):
                    raise ValueError("no check to recover")
                last = record["attempts"][-1]
                if last.get("status") != "running":
                    raise ValueError("check is not recorded as running")
                if group_alive(last.get("child_pgid")):
                    raise ValueError("recorded process group is still alive")
                last.update(status="interrupted", reason=args.reason,
                            after=CHECK.fingerprint(root, last["content_only"]),
                            after_content=CHECK.fingerprint(root, True), ended=time.time())
                log = safe_path(store / last["log"])
                if log.is_file():
                    last["log_hash"] = CHECK.file_hash(log)
                write_json(path, record)
                print(f"recovered interrupted check: {args.id}")
            else:
                result = report_state(root, store, getattr(args, "id", None))
                print(json.dumps(result, sort_keys=True))
                return int("invalid_receipts" in result)
    except (OSError, ValueError, KeyError, IndexError, TypeError, subprocess.SubprocessError) as error:
        print(f"pipeline invalid: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
