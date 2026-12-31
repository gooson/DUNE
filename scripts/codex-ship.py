#!/usr/bin/env python3
"""Record and resume a DUNE shipment without performing remote writes."""

import argparse
import contextlib
import fcntl
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import time


sys.dont_write_bytecode = True
SPEC = importlib.util.spec_from_file_location("codex_pipeline", Path(__file__).with_name("codex-pipeline.py"))
PIPELINE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(PIPELINE)
REPO = "gooson/DUNE"
SHA = re.compile(r"[0-9a-f]{40}")
STEPS = ("attachment", "main-sync", "project-regen", "owned-resources", "worktree", "local-branch", "remote-branch")
CHECK_RESULTS = ("pass", "pending", "infrastructure", "fail", "unknown", "skipped", "accepted_skip")
PROJECT_ROOTS = (
    "DUNE/", "Shared/", "DUNEWatch/", "DUNEWidget/", "DUNEVision/", "DUNEVisionWidgets/",
    "DUNETests/", "DUNEWatchTests/", "DUNEUITests/", "DUNEWatchUITests/",
)


def git(root, *args):
    return PIPELINE.CHECK.git(root, *args).removesuffix(b"\n").decode()


def require_sha(value):
    if not isinstance(value, str) or not SHA.fullmatch(value):
        raise ValueError("expected a full Git SHA")
    return value


def require_name(value):
    if not isinstance(value, str) or not value.strip() or len(value) > 200 or any(ord(c) < 32 for c in value):
        raise ValueError("invalid name")
    return value


def names(values):
    if not isinstance(values, list):
        raise ValueError("expected a list of names")
    return sorted(set(require_name(value) for value in values))


def branch_name(root, branch):
    require_name(branch)
    if branch == "main" or branch.startswith("-"):
        raise ValueError("ship requires a feature branch")
    git(root, "check-ref-format", f"refs/heads/{branch}")
    return branch


def current_head(root, branch):
    if git(root, "branch", "--show-current") != branch:
        raise ValueError("ship contract requires the owning branch checkout")
    return require_sha(git(root, "rev-parse", "HEAD"))


@contextlib.contextmanager
def ledger(root, branch):
    common = Path(git(root, "rev-parse", "--path-format=absolute", "--git-common-dir")).resolve()
    key = hashlib.sha256(branch.encode()).hexdigest()
    store = PIPELINE.safe_path(common / "dune-ship" / key, directory=True)
    store.mkdir(mode=0o700, parents=True, exist_ok=True)
    lock = PIPELINE.safe_path(store / "ledger.lock")
    with os.fdopen(os.open(lock, os.O_RDWR | os.O_CREAT | os.O_NOFOLLOW, 0o600), "a+b") as handle:
        fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
        events = []
        for path in sorted(store.glob("*.json")):
            event = PIPELINE.read_json(path, {})
            index = len(events) + 1
            if path.name != f"{index:08}.json" or event.get("sequence") != index or event.get("branch") != branch or event.get("repository") != REPO:
                raise ValueError("ship ledger is inconsistent")
            # Earlier provisional receipts used the immediately preceding contract.
            # Preserve those immutable records and associate them on read.
            if event.get("kind") == "contract":
                event.setdefault("shipment", 1)
            else:
                contract = last_event(events, "contract")
                if contract is None:
                    raise ValueError("shipment event lacks a contract")
                event.setdefault("shipment", contract["shipment"])
                event.setdefault("contract_sequence", contract["sequence"])
            events.append(event)
        yield store, events


def append(store, events, branch, event):
    sequence = len(events) + 1
    event = dict(event, schema_version=1, sequence=sequence, branch=branch,
                 repository=REPO, recorded_at=time.time())
    destination = PIPELINE.safe_path(store / f"{sequence:08}.json")
    # Publish a complete immutable record; an existing sequence is never replaced.
    with tempfile.NamedTemporaryFile(mode="w", dir=store, delete=False, encoding="utf-8") as handle:
        temporary = Path(handle.name)
        try:
            json.dump(event, handle, indent=2)
            handle.write("\n")
            handle.flush()
            os.fsync(handle.fileno())
            os.link(temporary, destination)
        finally:
            temporary.unlink(missing_ok=True)
    events.append(event)
    return event


def last_event(events, kind, head=None, *, contract_sequence=None, shipment=None):
    return next((event for event in reversed(events) if event.get("kind") == kind
                 and (head is None or event.get("head") == head)
                 and (contract_sequence is None or event.get("contract_sequence") == contract_sequence)
                 and (shipment is None or event.get("shipment") == shipment)), None)


def contract_for(events):
    contract = last_event(events, "contract")
    if contract is None:
        raise ValueError("record the ship contract first")
    return contract


def begin(root, store, events, branch, args):
    head = current_head(root, branch)
    policy = {"local_phases": names(args.local_phase), "user_checks": names(args.require_check),
              "all_checks": args.require_all_checks, "optional_ci": args.optional_ci}
    previous = last_event(events, "contract")
    shipment = len(events) + 1
    if previous:
        previous_observation = last_event(events, "observation", contract_sequence=previous["sequence"])
        if previous_observation and previous_observation["decision"] == "merged" and previous["head"] != head:
            finalized = finalization_status(events, previous, previous_observation)
            if any(finalized.get(step) not in ("done", "skipped") for step in STEPS):
                raise ValueError("merged shipment must be finalized before reusing its branch")
        else:
            shipment = previous["shipment"]
            if previous_observation and previous_observation["decision"] == "merged" and previous["policy"] != policy:
                raise ValueError("cannot change the verification contract after merge")
            if policy != previous["policy"] and not args.reason:
                raise ValueError("changed verification contract requires its reason")
            if previous["head"] == head and previous["policy"] == policy:
                if previous["worktree"] != str(root):
                    raise ValueError("contract is owned by a different checkout")
                return previous
    return append(store, events, branch, {"kind": "contract", "head": head, "shipment": shipment,
                                         "policy": policy, "worktree": str(root), "reason": args.reason})


def normalized_snapshot(snapshot, branch, head):
    if not isinstance(snapshot, dict) or snapshot.get("repository") != REPO or snapshot.get("branch") != branch:
        raise ValueError("wrong remote repository or branch")
    base_head = require_sha(snapshot["base_head"])
    remote_head = snapshot["remote_head"]
    if remote_head is not None:
        require_sha(remote_head)
    pr = snapshot["pr"]
    if pr is not None:
        if not isinstance(pr, dict) or type(pr.get("number")) is not int or pr["number"] <= 0:
            raise ValueError("invalid PR number")
        if (pr.get("head_repository"), pr.get("base_repository"), pr.get("head"), pr.get("base"), pr.get("head_sha")) != (REPO, REPO, branch, "main", head):
            raise ValueError("PR repository, branch, base, or verified SHA mismatch")
        require_sha(pr["base_sha"])
        if pr["state"] not in ("open", "closed", "merged") or type(pr["draft"]) is not bool or not (type(pr["mergeable"]) is bool or pr["mergeable"] is None):
            raise ValueError("invalid PR status")
        if pr["state"] == "merged":
            require_sha(pr["merge_sha"])
        elif pr.get("merge_sha") is not None:
            raise ValueError("unmerged PR cannot have a merge receipt")
        pr = {key: pr.get(key) for key in ("number", "head_repository", "base_repository", "head", "base", "head_sha", "base_sha", "state", "draft", "mergeable", "merge_sha")}
    required = snapshot["required_checks"]
    if required is not None:
        required = names(required)
    checks = snapshot["checks"]
    if not isinstance(checks, list):
        raise ValueError("expected a check list")
    normalized = []
    for check in checks:
        if check["sha"] != head or check["result"] not in CHECK_RESULTS:
            raise ValueError("check is stale or its result is invalid")
        item = {"name": require_name(check["name"]), "sha": head, "result": check["result"]}
        for field in ("run_id", "job_id", "attempt"):
            if field in check:
                if type(check[field]) is not int or check[field] < 1:
                    raise ValueError("invalid CI identifier")
                item[field] = check[field]
        normalized.append(item)
    if type(snapshot["checks_complete"]) is not bool:
        raise ValueError("check inventory completeness is unknown")
    return {"base_head": base_head, "remote_head": remote_head, "pr": pr, "required_checks": required,
            "checks_complete": snapshot["checks_complete"], "checks": normalized}


def local_evidence(root, branch, contract):
    if (str(root) != contract["worktree"] or current_head(root, branch) != contract["head"]
            or git(root, "status", "--porcelain", "--untracked-files=all")):
        return {"current": False, "phases": {}}
    store = root / PIPELINE.STATE_DIR
    results = {}
    cache = {}
    for name in contract["policy"]["local_phases"]:
        try:
            path = store / f"phase-{PIPELINE.key_for(name)}.json"
            record = PIPELINE.read_json(path, {})
            if record.get("phase") != name or record.get("worktree") != str(root):
                raise ValueError("phase identity mismatch")
            phase = PIPELINE.phase_status(root, store, record, cache)
            results[name] = phase["status"]
        except (ValueError, OSError, KeyError, TypeError, subprocess.SubprocessError):
            results[name] = "missing_or_stale"
    return {"current": bool(results) and all(status == "passed" for status in results.values()), "phases": results}


def chat_identity():
    value = os.getenv("CODEX_THREAD_ID")
    return require_name(value) if value else None


def attached(events, contract, pr):
    chat = chat_identity()
    if chat is None:
        return False
    latest = next((event for event in reversed(events) if event.get("kind") == "finalization"
                   and event.get("shipment") == contract["shipment"] and event.get("step") == "attachment"
                   and event.get("pr") == pr and event.get("chat_id") == chat), None)
    return bool(latest and latest["status"] == "done")


def decide(snapshot, policy, local_ready, attachment):
    pr = snapshot["pr"]
    if pr and pr["state"] == "merged":
        return "merged", "remote merge confirmed; finalize remaining obligations"
    if pr and pr["state"] == "closed":
        return "blocked", "PR closed without merge"
    if snapshot["remote_head"] is None:
        if pr:
            return "blocked", "open PR has no confirmed remote head"
        return "push", "remote branch absent; use scoped SHA-pinned push"
    if snapshot["remote_head"] != policy["head"]:
        return "blocked", "remote branch differs; reconcile without forcing"
    if pr is None:
        return "create_pr", "verified remote head has no PR"
    if not attachment:
        return "attach_pr", "confirm PR attachment in this chat"
    if not local_ready:
        return "validate_local", "local evidence missing or stale"
    if pr["draft"]:
        return "ready_pr", "review current result and mark PR ready"
    if pr["mergeable"] is not True:
        return "blocked", "mergeability unavailable or conflict"
    if pr["base_sha"] != snapshot["base_head"]:
        return "observe", "published base differs from current main; refresh integration proof"
    if snapshot["required_checks"] is None or not snapshot["checks_complete"]:
        return "observe", "required checks or complete head inventory unknown"
    checks = snapshot["checks"]
    required = set(snapshot["required_checks"]) | set(policy["user_checks"])
    if policy["all_checks"] and not checks:
        return "observe", "user-required check inventory is empty"
    if policy["all_checks"]:
        required.update(check["name"] for check in checks)
    for name in sorted(required):
        matching = [check["result"] for check in checks if check["name"] == name]
        accepted = ("pass",) if policy["all_checks"] or name in policy["user_checks"] else ("pass", "accepted_skip")
        if not matching or any(result not in accepted for result in matching):
            return "wait_checks", f"required check incomplete or failed: {name}"
    if any(check["result"] in ("fail", "unknown") for check in checks):
        return "investigate", "CI failure or cancellation cause unresolved"
    if policy["optional_ci"] == "wait" and any(check["result"] in ("pending", "infrastructure") for check in checks):
        return "wait_checks", "plan requires optional CI completion"
    return "merge_candidate", "verified local/required checks; recheck remote protections and merge exact head"


def observe(root, store, events, branch, raw):
    contract = contract_for(events)
    head = contract["head"]
    snapshot = normalized_snapshot(raw, branch, head)
    previous_merge = next((event for event in reversed(events) if event.get("kind") == "observation"
                           and event.get("shipment") == contract["shipment"]
                           and event.get("head") == head and event.get("decision") == "merged"), None)
    pr = snapshot["pr"]
    known_pr = next((event["snapshot"]["pr"] for event in reversed(events)
                     if event.get("kind") == "observation" and event.get("shipment") == contract["shipment"]
                     and event["snapshot"]["pr"]), None)
    if known_pr and (not pr or known_pr["number"] != pr["number"]):
        raise ValueError("observation does not match the known PR")
    if previous_merge and (not pr or pr["state"] != "merged" or pr["merge_sha"] != previous_merge["snapshot"]["pr"]["merge_sha"]):
        raise ValueError("observation conflicts with the confirmed merge")
    local = {"current": False, "phases": {}}
    if not pr or pr["state"] != "merged":
        try:
            local = local_evidence(root, branch, contract)
        except (ValueError, subprocess.SubprocessError):
            pass
    decision, reason = decide(snapshot, dict(contract["policy"], head=head), local["current"],
                              bool(pr and attached(events, contract, pr["number"])))
    return append(store, events, branch, {"kind": "observation", "head": head, "shipment": contract["shipment"],
                                         "contract_sequence": contract["sequence"], "chat_id": chat_identity(),
                                         "snapshot": snapshot, "local": local, "decision": decision, "reason": reason})


def merge_parent(root, merge, head):
    parents = git(root, "rev-list", "--parents", "-n", "1", merge).split()
    if len(parents) != 3 or parents[2] != head:
        raise ValueError("commit is not the verified ordinary merge of this head")
    return parents[1]


def merged_pr(events, contract):
    observed = last_event(events, "observation", contract_sequence=contract["sequence"])
    if not observed or observed["decision"] != "merged":
        raise ValueError("remote merge is not confirmed")
    return observed["snapshot"]["pr"]


def regen_plan(root, events, contract):
    merge = merged_pr(events, contract)["merge_sha"]
    parent = merge_parent(root, merge, contract["head"])
    # Compare the actual merge to its first parent, even after later main updates.
    # Disabling rename detection keeps both sides of moves across target boundaries.
    paths = PIPELINE.CHECK.git(root, "diff", "--name-only", "--no-renames", "-z", parent, merge, "--")
    changed = [os.fsdecode(path) for path in paths.split(b"\0") if path]
    inputs = [path for path in changed if path.startswith(PROJECT_ROOTS)
              or path == "scripts/lib/regen-project.sh"]
    return {"merge_sha": merge, "first_parent": parent, "changed_count": len(changed),
            "project_inputs": inputs, "decision": "regenerate" if inputs else "skip"}


def finalize(root, store, events, branch, args):
    contract = contract_for(events)
    observed = last_event(events, "observation", contract_sequence=contract["sequence"])
    if not observed or not observed["snapshot"]["pr"]:
        raise ValueError("record a fresh PR observation first")
    pr = observed["snapshot"]["pr"]
    if args.status == "skipped" and args.step in ("attachment", "main-sync", "local-branch", "remote-branch"):
        raise ValueError("required finalization step cannot be skipped")
    if args.step != "attachment" and pr["state"] != "merged":
        raise ValueError("finalization requires confirmed remote merge")
    if args.pr != pr["number"] or args.head != contract["head"]:
        raise ValueError("finalization does not match verified PR and head")
    if args.step == "project-regen" and args.status == "skipped":
        if regen_plan(root, events, contract)["decision"] != "skip":
            raise ValueError("project inputs changed; regeneration cannot be skipped")
    if args.step == "attachment" and chat_identity() is None:
        raise ValueError("attachment needs the current Codex chat identity")
    if args.status == "done":
        if args.step == "main-sync":
            git(root, "merge-base", "--is-ancestor", pr["merge_sha"], "refs/heads/main")
        elif args.step == "worktree":
            worktrees = [entry.removeprefix("worktree ") for entry in
                         git(root, "worktree", "list", "--porcelain", "-z").split("\0")
                         if entry.startswith("worktree ")]
            if Path(contract["worktree"]).exists() or contract["worktree"] in worktrees:
                raise ValueError("own worktree is still present")
        elif args.step == "local-branch":
            if git(root, "for-each-ref", "--format=%(refname)", f"refs/heads/{branch}"):
                raise ValueError("local branch is still present")
        elif args.step == "remote-branch":
            if args.input is None:
                raise ValueError("remote branch completion requires a fresh remote snapshot via --input")
            current = observe(root, store, events, branch, read_snapshot(args.input))
            if current["decision"] != "merged" or current["snapshot"]["remote_head"] is not None:
                raise ValueError("remote branch is still present or merge is unconfirmed")
    return append(store, events, branch, {"kind": "finalization", "head": contract["head"], "shipment": contract["shipment"],
                "contract_sequence": contract["sequence"], "chat_id": chat_identity(), "pr": pr["number"], "merge_sha": pr.get("merge_sha"), "step": args.step,
                "status": args.status, "reason": require_name(args.reason)})


def cleanup_check(root, events, branch):
    """Read-only proof for the current shipment's owner-scoped cleanup."""
    contract = contract_for(events)
    pr = merged_pr(events, contract)
    if git(root, "remote", "get-url", "origin") not in (
            "git@github.com:gooson/DUNE.git", "git@github.com:gooson/DUNE",
            "https://github.com/gooson/DUNE.git", "https://github.com/gooson/DUNE"):
        raise ValueError("unexpected origin for cleanup")
    merge = require_sha(pr["merge_sha"])
    merge_parent(root, merge, contract["head"])
    git(root, "merge-base", "--is-ancestor", merge, "refs/remotes/origin/main")
    ref = f"refs/heads/{branch}"
    entries = [dict(field.partition(" ")[::2] for field in record.split("\0") if field)
               for record in git(root, "worktree", "list", "--porcelain", "-z").strip("\0").split("\0\0")]
    target = Path(contract["worktree"])
    if target.resolve() == Path(entries[0]["worktree"]).resolve():
        raise ValueError("primary checkout is protected")
    matching = [item for item in entries if Path(item["worktree"]) == target]
    if matching:
        item = matching[0]
        if item.get("HEAD") != contract["head"] or item.get("branch") != ref or "locked" in item or "prunable" in item:
            raise ValueError("worktree registration changed or is protected")
        if target.is_symlink() or not target.is_dir() or git(target, "status", "--porcelain", "--untracked-files=all"):
            raise ValueError("worktree is dirty, missing, or symlinked")
    elif target.exists() or any(item.get("branch") == ref for item in entries):
        raise ValueError("worktree path or branch ownership changed")
    local_ref = git(root, "for-each-ref", "--format=%(objectname)", ref)
    if local_ref and local_ref != contract["head"]:
        raise ValueError("local branch advanced")
    return {"pr": pr["number"], "head": contract["head"], "merge_sha": merge, "ref": ref,
            "worktree": str(target), "worktree_present": bool(matching), "local_branch_present": bool(local_ref),
            "notice": "owner authorization, process/ignored-file inventory, resource checks and locks remain required"}


def finalization_status(events, contract, observation, chat=None):
    latest = {}
    if observation and observation["snapshot"]["pr"]:
        number = observation["snapshot"]["pr"]["number"]
        for event in events:
            if (event.get("kind") != "finalization" or event.get("pr") != number
                    or event.get("shipment") != contract["shipment"]):
                continue
            if event["step"] == "attachment":
                if event.get("chat_id") is not None and (chat is None or event["chat_id"] == chat):
                    latest[event["step"]] = event["status"]
            elif event.get("contract_sequence") == contract["sequence"]:
                latest[event["step"]] = event["status"]
    if observation and observation["snapshot"]["remote_head"] is not None and latest.get("remote-branch") == "done":
        latest["remote-branch"] = "deferred"
    return latest


def report(events, include_history=False):
    contract = contract_for(events)
    observation = last_event(events, "observation", contract_sequence=contract["sequence"])
    latest = finalization_status(events, contract, observation, chat_identity() or "missing-chat")
    result = {"contract": contract, "last_observation": observation, "finalization": latest,
              "outstanding": [step for step in STEPS if latest.get(step) not in ("done", "skipped")],
              "history_count": len(events), "notice": "historical observations; refresh remote state before any write"}
    if include_history:
        result["history"] = events
    return result


def read_snapshot(path):
    return json.load(sys.stdin) if path == "-" else json.loads(Path(path).read_text())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="action", required=True)
    for action in ("begin", "observe", "finalize", "cleanup-check", "regen-plan", "report"):
        item = sub.add_parser(action)
        item.add_argument("--branch", required=True)
        if action == "begin":
            item.add_argument("--local-phase", action="append", required=True)
            item.add_argument("--require-check", action="append", default=[])
            item.add_argument("--require-all-checks", action="store_true")
            item.add_argument("--optional-ci", choices=("wait", "local"), default="local",
                              help="default: ship on verified local and required checks; wait only when requested")
            item.add_argument("--reason")
        elif action == "observe":
            item.add_argument("--input", default="-")
        elif action == "report":
            item.add_argument("--history", action="store_true")
        elif action == "finalize":
            item.add_argument("--pr", type=int, required=True)
            item.add_argument("--head", required=True)
            item.add_argument("--step", choices=STEPS, required=True)
            item.add_argument("--status", choices=("done", "deferred", "skipped"), required=True)
            item.add_argument("--reason", required=True)
            item.add_argument("--input", help="fresh remote snapshot for remote-branch completion")
    args = parser.parse_args()
    try:
        root = PIPELINE.CHECK.repo_root()
        branch = branch_name(root, args.branch)
        with ledger(root, branch) as (store, events):
            if args.action == "begin":
                result = begin(root, store, events, branch, args)
            elif args.action == "observe":
                raw = read_snapshot(args.input)
                result = observe(root, store, events, branch, raw)
            elif args.action == "finalize":
                result = finalize(root, store, events, branch, args)
            elif args.action == "cleanup-check":
                result = cleanup_check(root, events, branch)
            elif args.action == "regen-plan":
                result = regen_plan(root, events, contract_for(events))
            else:
                result = report(events, args.history)
        print(json.dumps(result, indent=2))
        return 0
    except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError) as error:
        print(f"ship state: {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
