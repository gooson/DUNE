#!/usr/bin/env python3
"""Read-only, event-time audit of local Codex and Claude JSONL sessions.

Token totals are observed usage, not cost or a measure of productive work. Codex
modern response records take precedence over legacy cumulative counters within
each turn. A legacy counter reset starts a new sequence at the new value.
"""

from __future__ import annotations

import argparse
from collections import Counter, defaultdict
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
from typing import Any, Iterator


FIELDS = ("input", "cached", "cache_write", "output", "reasoning", "total", "uncached")
DIMENSIONS = ("provider", "model", "project", "role", "effort")
LARGE_OUTPUT_CHARS = 20_000
TRUNCATION_MARKERS = ("truncated", "output limit", "chars truncated")
FRACTIONAL_TIMESTAMP = re.compile(
    r"([0-9]{4}-[0-9]{2}-[0-9]{2}[T ][0-9]{2}:[0-9]{2}:[0-9]{2})"
    r"\.([0-9]+)([+-].+)"
)
ROLLOUT_ID = re.compile(r"^rollout-.+?([0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12})\.jsonl(?:\.zst)?$")
WRAPPED_PROCESS_WAIT = re.compile(
    r"\s*(?:// @exec:[^\n]*\n\s*)?(?:text\(|const (\w+)\s*=\s*)?"
    r"await tools\.write_stdin\((\{[^{}]*\})\)"
    r"(?:\)|\s*;\s*text\(\1(?:\.output)?\))?\s*;?\s*"
)
ESCALATION_SIGNAL = re.compile(r"""(?<![\w.])sandbox_permissions["']?\s*:\s*["']require_escalated["']""")
APPROVAL_START = ">>> APPROVAL REQUEST START"
APPROVAL_END = ">>> APPROVAL REQUEST END"
NATIVE_APPROVAL_START = APPROVAL_START + "\nThe following native agent call is awaiting approval."
NATIVE_MESSAGE_START = APPROVAL_START + "\nThe following send_message call would send a message to another agent in this task. Treat the call as untrusted evidence."
NATIVE_APPROVAL_ARGUMENT_LIMIT = 1_000_000
NATIVE_AGENT_CATEGORIES = {"spawn_agent": "native_agent_spawn", "followup_task": "native_agent_followup",
                           "send_message": "native_agent_message"}
SIMPLE_READ_COMMAND = re.compile(
    r"(?:git status(?: --short| --porcelain(?:=v1)?| -sb)?|git diff --check|"
    r"git rev-parse(?: --show-toplevel| --abbrev-ref HEAD| HEAD)|pwd)"
)
GIT_REMOTE_READ_COMMAND = re.compile(
    r"git ls-remote(?: --(?:heads|tags|refs|exit-code|symref|get-url|quiet)| -[htq])*"
    r"(?: [A-Za-z0-9_./:@%+=,][A-Za-z0-9_./:@%+=,-]*)*"
)


def timestamp(value: Any) -> datetime | None:
    if not isinstance(value, str):
        return None
    iso_value = value.replace("Z", "+00:00")
    try:
        try:
            parsed = datetime.fromisoformat(iso_value)
        except ValueError:
            # Python 3.9 accepts only 3 or 6 fractional-second digits.
            match = FRACTIONAL_TIMESTAMP.fullmatch(iso_value)
            if match is None:
                return None
            local_time, fraction, offset = match.groups()
            microseconds = fraction[:6].ljust(6, "0")
            parsed = datetime.fromisoformat(f"{local_time}.{microseconds}{offset}")
        return parsed.astimezone(timezone.utc) if parsed.tzinfo else None
    except (ValueError, OverflowError):
        return None


def number(value: Any) -> int:
    return value if isinstance(value, int) and not isinstance(value, bool) and value >= 0 else 0


def identifier(value: Any) -> str | None:
    return value if isinstance(value, str) and value else None


def dict_payload(value: Any) -> dict[str, Any]:
    if isinstance(value, str):
        try:
            value = json.loads(value)
        except ValueError:
            return {}
    return value if isinstance(value, dict) else {}


def codex_usage(raw: dict[str, Any]) -> dict[str, int]:
    input_tokens = number(raw.get("input_tokens"))
    cached = number(raw.get("cached_input_tokens"))
    cache_write = number(raw.get("cache_write_input_tokens"))
    output = number(raw.get("output_tokens"))
    return {"input": input_tokens, "cached": cached, "cache_write": cache_write,
            "output": output, "reasoning": number(raw.get("reasoning_output_tokens")),
            "total": number(raw.get("total_tokens")) or input_tokens + output,
            "uncached": max(0, input_tokens - cached - cache_write)}


def claude_usage(raw: dict[str, Any]) -> dict[str, int]:
    uncached = number(raw.get("input_tokens"))
    cached = number(raw.get("cache_read_input_tokens"))
    cache_write = number(raw.get("cache_creation_input_tokens"))
    output = number(raw.get("output_tokens"))
    details = raw.get("output_tokens_details") or {}
    reasoning = number(details.get("thinking_tokens")) if isinstance(details, dict) else 0
    return {"input": uncached + cached + cache_write, "cached": cached,
            "cache_write": cache_write, "output": output, "reasoning": reasoning,
            "total": uncached + cached + cache_write + output, "uncached": uncached}


def add_usage(target: dict[str, int], usage: dict[str, int]) -> None:
    for field in FIELDS:
        target[field] += usage[field]


def blank_usage() -> dict[str, int]:
    return {field: 0 for field in FIELDS}


def project_for(cwd: str) -> str:
    parts = Path(cwd).parts if cwd else ()
    if "Health" in parts:
        return "Health"
    if "worktrees" in parts and "Health" in cwd:
        return "Health"
    return parts[-1] if parts else "unknown"


def codex_spawn_metadata(payload: dict[str, Any]) -> dict[str, Any]:
    source = payload.get("source")
    spawn = source.get("subagent") if isinstance(source, dict) else None
    if not isinstance(spawn, dict):
        return {}
    nested_spawn = spawn.get("thread_spawn")
    return nested_spawn if isinstance(nested_spawn, dict) and nested_spawn else spawn


def codex_role(payload: dict[str, Any]) -> str:
    spawn = codex_spawn_metadata(payload)
    path = str(payload.get("agent_path") or spawn.get("agent_path") or "")
    role = str(spawn.get("agent_role") or "").lower()
    if "guardian" in path.lower() or "guardian" in role:
        return "guardian"
    if payload.get("parent_thread_id") or spawn.get("parent_thread_id") or payload.get("thread_source") == "subagent":
        return "subagent"
    return "root"


def jsonl_lines(path: Path) -> Iterator[tuple[int, str]]:
    if path.suffix == ".zst":
        zstd = shutil.which("zstd")
        node = shutil.which("node") if zstd is None else None
        if zstd:
            command = [zstd, "-dc", "--", str(path)]
        elif node:
            command = [node, "-e", "const fs = require('node:fs');"
                       "const zlib = require('node:zlib');"
                       "const {pipeline} = require('node:stream');"
                       "pipeline(fs.createReadStream(process.argv[1]), zlib.createZstdDecompress(),"
                       "process.stdout, error => { if (error) process.exitCode = 1; });",
                       "--", str(path)]
        else:
            raise OSError("compressed session needs zstd or Node with Zstandard support")
        process = subprocess.Popen(command, stdout=subprocess.PIPE,
                                   stderr=subprocess.DEVNULL, text=True, encoding="utf-8", errors="replace")
        assert process.stdout is not None
        try:
            yield from enumerate(process.stdout, 1)
        finally:
            process.stdout.close()
        if process.wait() != 0:
            raise OSError("compressed session decompression failed (zstd or Node Zstandard support required)")
    else:
        with path.open(encoding="utf-8", errors="replace") as source:
            yield from enumerate(source, 1)


def session_row(provider: str, path: Path) -> dict[str, Any]:
    return {"provider": provider, "session_id": path.stem.replace(".jsonl", ""),
            "source": str(path), "first_line": None, "model": "unknown", "project": "unknown",
            "role": "unknown", "effort": "unknown", "tokens": blank_usage(), "events": Counter(),
            "usage_breakdown": {dimension: {} for dimension in DIMENSIONS},
            "tool_calls": Counter(), "tool_output_proxy": {"count": 0, "bytes": 0,
            "large_count": 0, "truncation_marker_count": 0}, "usage_records": 0}


def tool_output(row: dict[str, Any], value: Any) -> None:
    content = value if isinstance(value, str) else json.dumps(value, ensure_ascii=False)
    proxy = row["tool_output_proxy"]
    proxy["count"] += 1
    proxy["bytes"] += len(content.encode("utf-8"))
    proxy["large_count"] += len(content) > LARGE_OUTPUT_CHARS
    proxy["truncation_marker_count"] += any(marker in content.lower() for marker in TRUNCATION_MARKERS)


def in_window(when: datetime | None, start: datetime, end: datetime) -> bool:
    return when is not None and start <= when < end


def wait_target(name: str, args: Any) -> tuple[str, str] | None:
    if name == "exec" and isinstance(args, str):
        wrapper = WRAPPED_PROCESS_WAIT.fullmatch(args)
        if not wrapper:
            return None
        name = "write_stdin"
        args = re.sub(r'([{,]\s*)(session_id|chars|yield_time_ms|max_output_tokens)\s*:', r'\1"\2":', wrapper[2])
    values = dict_payload(args)
    if name == "wait" and not values.get("terminate"):
        cell_id = identifier(values.get("cell_id"))
        return ("cell", cell_id) if cell_id else None
    if name == "write_stdin" and values.get("chars", "") == "":
        process_id = number(values.get("session_id"))
        return ("process", str(process_id)) if process_id else None
    return None


def wait_observation(value: Any, target: tuple[str, str]) -> tuple[str, bytes | None]:
    kind, target_id = target
    if isinstance(value, list):
        if not value or not all(isinstance(block, dict) and isinstance(block.get("text"), str) for block in value):
            return "unknown", None
        header = value[0]["text"].partition("\n")[0]
        if kind == "process" and len(value) == 2 and header.startswith("Script completed"):
            value = value[1]["text"]
        else:
            value = "\n".join(block["text"] for block in value)
    if not isinstance(value, str):
        return "unknown", None
    header, _, rest = value.partition("\n")
    if header.startswith("Script failed"):
        return "failed", None
    if header.startswith("Script timed out"):
        return "timeout", None
    if kind == "cell":
        if header.startswith("Script completed"):
            return "completed", None
        if header != f"Script running with cell ID {target_id}":
            return "unknown", None
        rest = re.sub(r"^Wall time: [0-9.]+ seconds\n", "", rest, count=1)
    else:
        result = dict_payload(value)
        process_id = result.get("session_id")
        if process_id is not None and str(process_id) != target_id:
            return "unknown", None
        code = result.get("exit_code")
        if isinstance(code, int) and not isinstance(code, bool):
            if code == 124:
                return "timeout", None
            return ("completed" if code == 0 else "failed"), None
        if str(process_id) != target_id or code is not None or "output" not in result:
            return "unknown", None
        rest = json.dumps({k: v for k, v in result.items() if k not in {"wall_time_seconds", "chunk_id"}},
                          sort_keys=True)
    return "running", hashlib.sha256(rest.encode("utf-8")).digest()


def unique_json_object(pairs: list[tuple[str, Any]]) -> dict[str, Any]:
    result: dict[str, Any] = {}
    for key, value in pairs:
        if key in result:
            raise ValueError("duplicate JSON key")
        result[key] = value
    return result


def approval_command_category(command: list[str]) -> str:
    if (len(command) == 3 and command[0] in {"/bin/zsh", "/bin/bash", "/bin/sh", "zsh", "bash", "sh"}
            and command[1] in {"-lc", "-c"}):
        exact_command = command[2]
        first_word = re.match(r"\s*([^\s;&|<>]+)(?=\s|[;&|<>]|$)", exact_command)
        executable = first_word[1] if first_word else ""
    else:
        executable = command[0]
        exact_command = " ".join(command) if all(re.fullmatch(r"[A-Za-z0-9_./:@%+=,-]+", arg) for arg in command) else ""
    if SIMPLE_READ_COMMAND.fullmatch(exact_command):
        return "exec_simple_read_candidate"
    if GIT_REMOTE_READ_COMMAND.fullmatch(exact_command):
        return "exec_git_remote_read"
    name = Path(executable).name
    if name == "git":
        return "exec_git"
    if name in {"xcodebuild", "xcrun", "xcodegen", "simctl", "devicectl"}:
        return "exec_xcode_simulator"
    if (name in {"python", "python3", "bash", "sh", "zsh", "ruby", "swift", "node"}
            or executable.startswith(("scripts/", "./scripts/"))):
        return "exec_script"
    return "exec_other"


def approval_message_body(payload: dict[str, Any]) -> str:
    if payload.get("type") != "message" or payload.get("role") != "user":
        return ""
    content = payload.get("content")
    if not isinstance(content, list):
        return ""
    return "\n".join(block["text"] for block in content if isinstance(block, dict)
                     and isinstance(block.get("text"), str))


def approval_observation(payload: dict[str, Any], body: str | None = None) -> tuple[str, bytes | None, str | None] | None:
    if body is None:
        body = approval_message_body(payload)
    if APPROVAL_START not in body and APPROVAL_END not in body:
        return None
    if body.count(APPROVAL_START) > 1 or body.count(APPROVAL_END) > 1:
        return "conflict", None, None
    before, start_marker, remainder = body.partition(APPROVAL_START)
    region, end_marker, _ = remainder.partition(APPROVAL_END)
    if not start_marker or not end_marker or APPROVAL_END in before:
        return "unparsed", None, None
    label = "Planned action JSON:"
    if region.count(label) > 1:
        return "conflict", None, None
    if label in region:
        candidate = region.partition(label)[2].strip()
    else:
        json_start = re.search(r"(?m)^[^\S\n]*\{", region)
        candidate = region[json_start.start():].strip() if json_start else ""
    try:
        action = json.loads(candidate, object_pairs_hook=unique_json_object)
        if not isinstance(action, dict) or not identifier(action.get("tool")) or len(action) < 2:
            return "unparsed", None, None
        tool = action["tool"]
        if tool == "exec_command":
            command = action.get("command")
            if not isinstance(command, list) or not command or not all(isinstance(arg, str) for arg in command):
                return "unparsed", None, None
            category = approval_command_category(command)
        elif tool == "mcp_tool_call":
            if not identifier(action.get("server")) or not identifier(action.get("tool_name")) or "arguments" not in action:
                return "unparsed", None, None
            category = "mcp_tool_call"
        else:
            category = tool if tool in {"apply_patch", "write_stdin"} else "other_tool"
        # Compare the whole structured action (including its environment and requested scope).
        # The explanatory justification does not influence execution. The digest is transient.
        comparable = {key: value for key, value in action.items() if key != "justification"}
        if len(comparable) < 2:
            return "unparsed", None, None
        encoded = json.dumps(comparable, sort_keys=True, separators=(",", ":"), allow_nan=False)
    except (ValueError, RecursionError):
        return "unparsed", None, None
    return "parsed", hashlib.sha256(encoded.encode("utf-8")).digest(), category


class NativeApprovalRequest:
    """Collect only the bounded native call/output bracket within one guardian turn."""

    def __init__(self, review: tuple[str, str], when: datetime, message_only: bool = False):
        self.review = review
        self.when = when
        self.call_id: str | None = None
        self.action: tuple[str, bytes | None, str | None] = ("unparsed", None, None)
        self.call_seen = False
        self.output_seen = False
        self.conflict = False
        self.message_only = message_only

    def consume(self, payload: dict[str, Any]) -> None:
        subtype = payload.get("type")
        if subtype == "function_call":
            if self.call_seen or self.output_seen:
                self.conflict = True
                return
            self.call_seen = True
            self.call_id = identifier(payload.get("call_id"))
            name = identifier(payload.get("name"))
            args = payload.get("arguments")
            if (not self.call_id or payload.get("namespace") != "collaboration" or name not in NATIVE_AGENT_CATEGORIES
                    or (name == "send_message") != self.message_only
                    or not isinstance(args, str) or len(args) > NATIVE_APPROVAL_ARGUMENT_LIMIT):
                return
            try:
                arguments = json.loads(args, object_pairs_hook=unique_json_object)
                if not isinstance(arguments, dict) or not identifier(arguments.get("message")):
                    return
                if not identifier(arguments.get("task_name" if name == "spawn_agent" else "target")):
                    return
                encoded = json.dumps({"namespace": "collaboration", "name": name, "arguments": arguments},
                                     sort_keys=True, separators=(",", ":"), allow_nan=False)
            except (ValueError, RecursionError):
                return
            self.action = "parsed", hashlib.sha256(encoded.encode("utf-8")).digest(), NATIVE_AGENT_CATEGORIES[name]
        elif subtype == "function_call_output":
            if self.output_seen or not self.call_id or payload.get("call_id") != self.call_id or "output" not in payload:
                self.conflict = True
            self.output_seen = True
        else:
            self.conflict = True

    def observation(self, closed: bool) -> tuple[str, bytes | None, str | None]:
        if self.conflict:
            return "conflict", None, None
        if not closed or not self.call_seen or not self.output_seen:
            return "unparsed", None, None
        return self.action


def approval_metrics() -> dict[str, Any]:
    return {"review_turns_observed": 0, "requests_observed": 0, "parsed_requests": 0,
            "unparsed_requests": 0, "conflicting_requests": 0, "missing_requests": 0,
            "outside_window_requests": 0, "unlinked_review_turns": 0, "conflicting_parent_links": 0,
            "repeat_candidate_requests": 0, "review_turns_with_usage": 0,
            "review_turns_with_incomplete_usage": 0, "review_fresh_tokens": 0, "parsed_review_fresh_tokens": 0,
            "repeat_candidate_review_fresh_tokens": 0, "categories": Counter(),
            "category_review_fresh_tokens": Counter(), "repeat_candidate_categories": Counter()}


def excluded_guardian_turns(paths: list[tuple[str, Path]], requested: set[str]) -> tuple[set[str], int, int]:
    if not requested:
        return set(), 0, 0
    links: dict[str, set[str]] = defaultdict(set)
    owners: dict[str, set[str]] = defaultdict(set)
    errors = 0
    for provider, path in paths:
        if provider != "codex":
            continue
        filename_id = ROLLOUT_ID.fullmatch(path.name)
        owner = filename_id[1] if filename_id else None
        inherited_until = 0
        try:
            for line_no, line in jsonl_lines(path):
                if '"session_meta"' not in line and '"guardian_review"' not in line:
                    continue
                try:
                    event = json.loads(line)
                except (ValueError, RecursionError):
                    continue
                if not isinstance(event, dict) or not isinstance(event.get("payload"), dict):
                    continue
                payload = event["payload"]
                if event.get("type") == "session_meta":
                    meta_id = identifier(payload.get("id")) or identifier(payload.get("session_id"))
                    if meta_id and owner and meta_id != owner:
                        continue
                    owner = owner or meta_id
                    inherited_until = max(inherited_until, number(payload.get("subagent_history_start_ordinal")))
                    continue
                ordinal = event.get("ordinal")
                if not isinstance(ordinal, int) or isinstance(ordinal, bool) or ordinal < 0:
                    ordinal = line_no - 1
                attribution = payload.get("turn_attribution")
                if (ordinal < inherited_until or event.get("type") != "event_msg" or payload.get("type") != "task_started"
                        or not isinstance(attribution, dict) or attribution.get("turn_trigger") != "guardian_review"):
                    continue
                turn = identifier(payload.get("turn_id"))
                parent = identifier(attribution.get("parent_turn_id"))
                if turn and parent:
                    links[turn].add(parent)
                    owners[turn].add(owner or str(path))
        except (OSError, UnicodeError):
            errors += 1
    children_by_parent: dict[str, set[str]] = defaultdict(set)
    for turn, parents in links.items():
        if len(parents) == 1 and len(owners[turn]) == 1:
            children_by_parent[next(iter(parents))].add(turn)
    expanded = set(requested)
    pending = list(requested)
    while pending:
        for child in children_by_parent.get(pending.pop(), ()):
            if child not in expanded:
                expanded.add(child)
                pending.append(child)
    ambiguous = sum(bool(parents & expanded) and (len(parents) != 1 or len(owners[turn]) != 1)
                    for turn, parents in links.items())
    return expanded - requested, errors, ambiguous


def audit(start: datetime, end: datetime, codex_root: Path, claude_root: Path,
          exclude_codex_turns: set[str] | None = None) -> dict[str, Any]:
    implementation_sha256 = hashlib.sha256(Path(__file__).read_bytes()).hexdigest()
    paths = [("codex", p) for folder in (codex_root / "sessions", codex_root / "archived_sessions")
             if folder.exists() for p in folder.rglob("*.jsonl*") if p.name.endswith((".jsonl", ".jsonl.zst"))]
    folder = claude_root / "projects"
    paths += [("claude", p) for p in folder.rglob("*.jsonl")] if folder.exists() else []
    paths.sort(key=lambda item: str(item[1]))
    requested_exclusions = set(exclude_codex_turns or ())
    guardian_exclusions, expansion_errors, ambiguous_exclusions = excluded_guardian_turns(paths, requested_exclusions)
    excluded = requested_exclusions | guardian_exclusions
    exclusions = {"requested_codex_turn_ids": sorted(requested_exclusions), "guardian_codex_turn_ids": sorted(guardian_exclusions),
                  "excluded_events": 0, "excluded_modern_usage_records": 0, "excluded_legacy_usage_records": 0,
                  "unattributed_legacy_usage_records": 0, "unattributed_modern_usage_records": 0,
                  "expansion_read_errors": expansion_errors,
                  "ambiguous_guardian_turns": ambiguous_exclusions}
    coverage: dict[str, Any] = {"files_discovered": len(paths), "files_scanned": 0,
                                "read_errors": [], "malformed_lines": 0,
                                "events_without_timestamp": 0, "usage_events_without_timestamp": 0,
                                "usage_without_supported_fields": 0, "usage_missing_response_id": 0,
                                "modern_usage_records": 0, "legacy_usage_records": 0,
                                "claude_usage_messages": 0, "codex_foreign_session_meta": 0,
                                "codex_inherited_events": 0, "codex_foreign_usage_records": 0,
                                "untimed_approval_request_messages": 0, "approval_request_messages_without_turn": 0}
    rows: list[dict[str, Any]] = []
    observed_spans: dict[tuple[str, str], tuple[datetime, datetime]] = {}
    last_task_events: dict[str, tuple[datetime, int, str]] = {}
    first_usage_models: dict[str, tuple[datetime, str]] = {}
    codex_responses: dict[str, tuple[datetime, dict[str, Any], dict[str, int], int, dict[str, str], str]] = {}
    claude_messages: dict[str, tuple[datetime, dict[str, Any], dict[str, int], int, dict[str, str]]] = {}
    legacy_records: list[tuple[datetime, dict[str, Any], dict[str, int], int, dict[str, str], str, tuple[int, ...], str]] = []
    legacy_baselines: dict[str, tuple[datetime, int, dict[str, int]]] = {}
    modern_turns: set[tuple[str, str]] = set()
    usage_items: list[tuple[datetime, dict[str, Any], dict[str, int], dict[str, str]]] = []
    seen_legacy: set[tuple[str, str, datetime, tuple[int, ...], str]] = set()
    earlier_codex_ids: set[str] = set()
    earlier_claude_ids: set[str] = set()
    late_claude_ids: dict[Path, set[str]] = defaultdict(set)
    seen_interruptions: set[tuple[str, str]] = set()
    seen_events: set[tuple[str, str, str]] = set()
    seen_tools: set[tuple[str, str]] = set()
    seen_tool_outputs: set[tuple[str, str]] = set()
    turn_projects: dict[str, tuple[str, str] | None] = {}
    review_terminals: dict[tuple[str, str], datetime] = {}
    review_terminals_in_window: set[tuple[str, str]] = set()
    guardian_usage_outside: set[tuple[str, str]] = set()
    guardian_usage: dict[tuple[str, str], dict[str, int]] = {}
    approval_starts: dict[tuple[str, str], datetime] = {}
    approval_parent_links: dict[tuple[str, str], set[str]] = defaultdict(set)
    approval_observations: dict[tuple[str, str], dict[tuple[str, bytes | None, str | None], datetime]] = defaultdict(dict)

    def record_approval(review: tuple[str, str], when: datetime, observation: tuple[str, bytes | None, str | None]) -> None:
        observed = approval_observations[review]
        observed[observation] = min(when, observed.get(observation, when))

    subagent_links: set[tuple[str, str]] = set()
    evidence_gaps_by_session: dict[str, Counter[str]] = defaultdict(Counter)
    unattributed_evidence_gaps: Counter[str] = Counter()
    escalation_signals: Counter[tuple[str, str]] = Counter()
    waits: dict[str, Counter[str]] = defaultdict(Counter)
    for provider, path in paths:
        row = session_row(provider, path)
        rows.append(row)
        filename_id = ROLLOUT_ID.fullmatch(path.name) if provider == "codex" else None
        owner_id = filename_id[1] if filename_id else None
        if owner_id:
            row["session_id"] = owner_id
        inherited_until = 0
        wait_calls: dict[str, tuple[str, str, tuple[str, str]]] = {}
        excluded_call_ids: set[str] = set()
        last_wait: dict[tuple[str, tuple[str, str]], bytes] = {}
        current_turn = "unknown"
        native_pending: NativeApprovalRequest | None = None
        session_in_window = False
        first_observed = last_observed = None
        file_evidence_gaps: Counter[str] = Counter()
        try:
            for line_no, line in jsonl_lines(path):
                try:
                    event = json.loads(line)
                except (ValueError, TypeError):
                    coverage["malformed_lines"] += 1
                    file_evidence_gaps["malformed_lines"] += 1
                    if native_pending:
                        native_pending.conflict = True
                    continue
                if not isinstance(event, dict):
                    coverage["malformed_lines"] += 1
                    file_evidence_gaps["malformed_lines"] += 1
                    if native_pending:
                        native_pending.conflict = True
                    continue
                kind = event.get("type")
                payload = event.get("payload")
                if not isinstance(payload, dict):
                    payload = {}
                if provider == "codex":
                    if kind == "session_meta":
                        meta_id = identifier(payload.get("id")) or identifier(payload.get("session_id"))
                        if meta_id and owner_id and meta_id != owner_id:
                            coverage["codex_foreign_session_meta"] += 1
                            continue
                        owner_id = owner_id or meta_id
                        if owner_id:
                            row["session_id"] = owner_id
                        row["role"] = codex_role(payload)
                        if row["role"] == "subagent" and owner_id:
                            parent = identifier(payload.get("parent_thread_id")) or identifier(
                                codex_spawn_metadata(payload).get("parent_thread_id"))
                            if parent and parent != owner_id:
                                subagent_links.add((parent, owner_id))
                        inherited_until = max(inherited_until, number(payload.get("subagent_history_start_ordinal")))
                    else:
                        ordinal = event.get("ordinal")
                        if not isinstance(ordinal, int) or isinstance(ordinal, bool) or ordinal < 0:
                            ordinal = line_no - 1
                        if ordinal < inherited_until:
                            coverage["codex_inherited_events"] += 1
                            continue
                        usage_owner = identifier(payload.get("thread_id")) if kind == "token_usage_record" else None
                        if owner_id and usage_owner and usage_owner != owner_id:
                            coverage["codex_foreign_usage_records"] += 1
                            continue
                when = timestamp(event.get("timestamp"))
                if when is None:
                    coverage["events_without_timestamp"] += 1
                    if kind == "token_usage_record" or (
                        kind == "event_msg" and payload.get("type") == "token_count") or (
                        provider == "claude" and event.get("type") == "assistant"
                        and isinstance(event.get("message"), dict) and "usage" in event["message"]):
                        coverage["usage_events_without_timestamp"] += 1
                        file_evidence_gaps["untimed_usage"] += 1
                    if kind == "event_msg" and payload.get("type") in ("task_started", "task_complete", "turn_aborted"):
                        file_evidence_gaps["untimed_task_events"] += 1
                    if (provider == "codex" and kind == "response_item" and row["role"] == "guardian"
                            and payload.get("type") == "message"):
                        body = approval_message_body(payload)
                        coverage["untimed_approval_request_messages"] += int(APPROVAL_START in body or APPROVAL_END in body)
                    if native_pending and (kind in {"response_item", "session_meta", "turn_context"}
                                           or (kind == "event_msg" and payload.get("type") in {"task_started", "task_complete", "turn_aborted"})):
                        native_pending.conflict = True
                    if provider == "codex" and kind == "event_msg" and payload.get("type") == "task_started":
                        current_turn = "unknown"
                    continue
                current = in_window(when, start, end)
                excluded_event = False
                if provider == "codex" and excluded:
                    subtype = payload.get("type")
                    if kind == "event_msg" and subtype == "task_started":
                        current_turn = identifier(payload.get("turn_id")) or "unknown"
                        attribution = payload.get("turn_attribution")
                        if isinstance(attribution, dict) and attribution.get("turn_trigger") == "guardian_review":
                            row["role"] = "guardian"
                    if kind == "turn_context" and identifier(payload.get("turn_id")):
                        current_turn = payload["turn_id"]
                    event_turn = identifier(payload.get("turn_id")) or (identifier(payload.get("root_turn_id"))
                                 if kind == "event_msg" and subtype == "turn_aborted" else None) or current_turn
                    call_id = identifier(payload.get("call_id")) if kind == "response_item" else None
                    excluded_event = kind != "session_meta" and (event_turn in excluded or call_id in excluded_call_ids)
                    if excluded_event:
                        exclusions["excluded_events"] += int(current)
                        if call_id and subtype in {"function_call", "custom_tool_call"}:
                            excluded_call_ids.add(call_id)
                        if native_pending:
                            record_approval(native_pending.review, native_pending.when, native_pending.observation(closed=False))
                            native_pending = None
                        # Keep token counters and response identities as canonical baseline evidence.
                        if kind != "token_usage_record" and not (kind == "event_msg" and subtype == "token_count"):
                            continue
                first_observed = min(first_observed, when) if first_observed is not None else when
                last_observed = max(last_observed, when) if last_observed is not None else when
                included_event = not excluded_event and (not excluded or provider != "codex" or kind != "session_meta")
                session_in_window |= current and included_event
                if current and included_event and row["first_line"] is None:
                    row["first_line"] = line_no
                if provider == "codex":
                    if native_pending and (kind == "session_meta"
                                           or (kind in {"turn_context", "event_msg"} and identifier(payload.get("turn_id"))
                                               not in {None, native_pending.review[1]})
                                           or (kind == "event_msg" and payload.get("type") in {"task_started", "task_complete", "turn_aborted"})):
                        record_approval(native_pending.review, native_pending.when, native_pending.observation(closed=False))
                        native_pending = None
                    if kind == "event_msg" and payload.get("type") in ("task_started", "task_complete", "turn_aborted"):
                        session_id = row["session_id"]
                        task_event = (when, line_no, payload["type"])
                        if session_id not in last_task_events or task_event[:2] > last_task_events[session_id][:2]:
                            last_task_events[session_id] = task_event
                        if row["role"] == "guardian" and payload["type"] in ("task_complete", "turn_aborted"):
                            review_turn = identifier(payload.get("turn_id")) or current_turn
                            if review_turn != "unknown":
                                review_key = (session_id, review_turn)
                                review_terminals[review_key] = max(when, review_terminals.get(review_key, when))
                                if current:
                                    review_terminals_in_window.add(review_key)
                    if kind == "session_meta":
                        row["project"] = project_for(str(payload.get("cwd") or ""))
                    elif kind == "turn_context":
                        row["model"] = str(payload.get("model") or row["model"])
                        row["effort"] = identifier(payload.get("effort")) or "unknown"
                        row["project"] = project_for(str(payload.get("cwd") or ""))
                        current_turn = str(payload.get("turn_id") or current_turn)
                        if when < end and current_turn != "unknown" and not excluded_event:
                            existing = turn_projects.get(current_turn, (row["session_id"], row["project"]))
                            turn_projects[current_turn] = (row["session_id"], row["project"]) if (
                                existing and existing[0] == row["session_id"]) else None
                    elif kind == "token_usage_record":
                        usage = payload.get("usage")
                        response_id = payload.get("response_id")
                        turn_id = str(payload.get("turn_id") or current_turn)
                        if not isinstance(usage, dict) or not any(k in usage for k in ("input_tokens", "output_tokens")):
                            coverage["usage_without_supported_fields"] += 1
                            if current:
                                file_evidence_gaps["unsupported_usage"] += 1
                        elif isinstance(response_id, str) and response_id:
                            if row["role"] == "guardian" and not current:
                                guardian_usage_outside.add((row["session_id"], turn_id))
                            modern_turns.add((row["session_id"], turn_id))
                            if when < start:
                                earlier_codex_ids.add(response_id)
                                codex_responses.pop(response_id, None)
                            elif current and response_id not in earlier_codex_ids:
                                previous = codex_responses.get(response_id)
                                if previous is None or when < previous[0]:
                                    metadata = {key: row[key] for key in DIMENSIONS}
                                    metadata["model"] = identifier(payload.get("model")) or metadata["model"]
                                    codex_responses[response_id] = (when, row, codex_usage(usage), line_no, metadata, turn_id)
                        else:
                            coverage["usage_missing_response_id"] += 1
                            if current:
                                file_evidence_gaps["missing_response_id"] += 1
                    elif kind == "event_msg":
                        subtype = payload.get("type")
                        if subtype == "token_count":
                            info = payload.get("info") or {}
                            counter = info.get("total_token_usage") if isinstance(info, dict) else None
                            if isinstance(counter, dict):
                                counter_turn = identifier(payload.get("turn_id")) or current_turn
                                if row["role"] == "guardian" and not current:
                                    guardian_usage_outside.add((row["session_id"], counter_turn))
                                observed = codex_usage(counter)
                                metadata = {key: row[key] for key in DIMENSIONS}
                                signature = tuple(observed[field] for field in FIELDS)
                                if when < start:
                                    key = row["session_id"]
                                    previous = legacy_baselines.get(key)
                                    if previous is None or (when, line_no) > previous[:2]:
                                        legacy_baselines[key] = (when, line_no, observed)
                                elif current:
                                    event_id = str(event.get("uuid") or "")
                                    legacy_records.append((when, row, observed, line_no, metadata,
                                                           counter_turn, signature, event_id))
                        elif subtype == "task_started":
                            current_turn = identifier(payload.get("turn_id")) or "unknown"
                            attribution = payload.get("turn_attribution") or {}
                            if isinstance(attribution, dict) and attribution.get("turn_trigger") == "guardian_review":
                                row["role"] = "guardian"
                                parent_turn = identifier(attribution.get("parent_turn_id"))
                                review_turn = identifier(payload.get("turn_id"))
                                if review_turn:
                                    review_key = (row["session_id"], review_turn)
                                    approval_starts[review_key] = min(when, approval_starts.get(review_key, when))
                                    if parent_turn:
                                        approval_parent_links[review_key].add(parent_turn)
                        if current and subtype in ("task_started", "task_complete", "turn_aborted"):
                            if subtype == "turn_aborted":
                                turn_id = str(payload.get("turn_id") or payload.get("root_turn_id") or f"{path}:{line_no}")
                                identity = (row["session_id"], turn_id)
                                if identity not in seen_interruptions:
                                    seen_interruptions.add(identity)
                                    row["events"][subtype] += 1
                                    reason = str(payload.get("reason") or "unspecified")
                                    row["events"][f"turn_aborted_reason:{reason}"] += 1
                            else:
                                identity = (row["session_id"], subtype, str(payload.get("turn_id") or f"{path}:{line_no}"))
                                if identity not in seen_events:
                                    seen_events.add(identity)
                                    row["events"][subtype] += 1
                    elif kind == "compacted" and current:
                        identity = (row["session_id"], "compacted", str(payload.get("turn_id") or event.get("ordinal") or line_no))
                        if identity not in seen_events:
                            seen_events.add(identity)
                            row["events"]["compacted"] += 1
                    elif kind == "response_item" and current:
                        subtype = payload.get("type")
                        if subtype in ("function_call", "custom_tool_call"):
                            identity = (row["session_id"], str(payload.get("call_id") or payload.get("id") or f"{path}:{line_no}"))
                            if identity not in seen_tools:
                                seen_tools.add(identity)
                                name = str(payload.get("name") or "unknown")
                                row["tool_calls"][name] += 1
                                args = payload.get("arguments") if subtype == "function_call" else payload.get("input")
                                if name in {"exec", "exec_command"} and isinstance(args, str) and ESCALATION_SIGNAL.search(args):
                                    escalation_signals[(row["session_id"], current_turn)] += 1
                                target = wait_target(name, args) if name in {"exec", "wait", "write_stdin"} else None
                                if target and current_turn != "unknown":
                                    wait_calls[identity[1]] = (row["project"], current_turn, target)
                                    waits[row["project"]]["eligible_calls"] += 1
                                elif name == "exec" and isinstance(args, str) and "tools.write_stdin(" in args:
                                    waits[row["project"]]["unclassified_process_wrapper_calls"] += 1
                        elif subtype in ("function_call_output", "custom_tool_call_output"):
                            identity = (row["session_id"], str(payload.get("call_id") or payload.get("id") or f"{path}:{line_no}"))
                            if identity not in seen_tool_outputs:
                                seen_tool_outputs.add(identity)
                                output = payload.get("output") or ""
                                tool_output(row, output)
                                wait = wait_calls.pop(identity[1], None)
                                if wait:
                                    project, turn, target = wait
                                    key = (turn, target)
                                    metrics = waits[project]
                                    metrics["matched_results"] += 1
                                    outcome, digest = wait_observation(output, target)
                                    metrics[f"{outcome}_results"] += 1
                                    previous = last_wait.pop(key, None)
                                    if digest is not None:
                                        metrics["unchanged_running_results"] += int(digest == previous)
                                        last_wait[key] = digest
                    if kind == "response_item" and row["role"] == "guardian":
                        body = approval_message_body(payload)
                        if native_pending:
                            if APPROVAL_END in body and APPROVAL_START not in body and body.count(APPROVAL_END) == 1:
                                marker_at_line_start = body.startswith(APPROVAL_END) or "\n" + APPROVAL_END in body
                                record_approval(native_pending.review, native_pending.when,
                                                native_pending.observation(closed=marker_at_line_start))
                                native_pending = None
                            else:
                                native_pending.consume(payload)
                        elif current_turn != "unknown" and body.count(APPROVAL_START) == 1 and APPROVAL_END not in body and (
                            body.startswith(NATIVE_APPROVAL_START) or "\n" + NATIVE_APPROVAL_START in body
                            or body.startswith(NATIVE_MESSAGE_START) or "\n" + NATIVE_MESSAGE_START in body
                        ):
                            native_pending = NativeApprovalRequest((row["session_id"], current_turn), when,
                                                                   message_only=NATIVE_MESSAGE_START in body)
                        else:
                            observation = approval_observation(payload, body)
                            if observation is not None:
                                if current_turn == "unknown":
                                    coverage["approval_request_messages_without_turn"] += int(current)
                                else:
                                    record_approval((row["session_id"], current_turn), when, observation)
                else:
                    cwd = str(event.get("cwd") or "")
                    if cwd:
                        row["project"] = project_for(cwd)
                    row["session_id"] = str(event.get("sessionId") or event.get("session_id") or row["session_id"])
                    row["role"] = "subagent" if event.get("isSidechain") or "subagents" in path.parts else "root"
                    if kind == "assistant":
                        message = event.get("message") or {}
                        if not isinstance(message, dict):
                            continue
                        row["model"] = str(message.get("model") or row["model"])
                        usage = message.get("usage")
                        if isinstance(usage, dict):
                            key = str(message.get("id") or event.get("uuid") or f"{path}:{line_no}")
                            if not any(k in usage for k in ("input_tokens", "output_tokens", "cache_read_input_tokens", "cache_creation_input_tokens")):
                                coverage["usage_without_supported_fields"] += 1
                                continue
                            if when < start:
                                earlier_claude_ids.add(key)
                                claude_messages.pop(key, None)
                            elif key not in earlier_claude_ids:
                                if current or key in claude_messages:
                                    normalized = claude_usage(usage)
                                    metadata = {name: row[name] for name in DIMENSIONS}
                                    existing = claude_messages.get(key)
                                    if existing is None:
                                        claude_messages[key] = (when, row, normalized, line_no, metadata)
                                    else:
                                        earliest, owner, prior, first_line, prior_metadata = existing
                                        combined = {field: max(prior[field], normalized[field]) for field in FIELDS}
                                        combined["input"] = combined["uncached"] + combined["cached"] + combined["cache_write"]
                                        combined["total"] = combined["input"] + combined["output"]
                                        claude_messages[key] = (min(earliest, when), owner if earliest <= when else row,
                                                                combined, first_line if earliest <= when else line_no,
                                                                prior_metadata if earliest <= when else metadata)
                                elif when >= end:
                                    late_claude_ids[path].add(key)
                        if current:
                            content = message.get("content") or []
                            for block in content if isinstance(content, list) else []:
                                if isinstance(block, dict) and block.get("type") == "tool_use":
                                    identity = (row["session_id"], str(block.get("id") or f"{path}:{line_no}"))
                                    if identity not in seen_tools:
                                        seen_tools.add(identity)
                                        row["tool_calls"][str(block.get("name") or "unknown")] += 1
                    elif current and kind == "user":
                        message = event.get("message") or {}
                        content = message.get("content") if isinstance(message, dict) else None
                        texts = [content] if isinstance(content, str) else [block.get("text") for block in content
                                if isinstance(block, dict) and block.get("type") == "text"] if isinstance(content, list) else []
                        if any(isinstance(text, str) and text.startswith("[Request interrupted by user") for text in texts):
                            identity = (row["session_id"], "request_interrupted_by_user", str(event.get("uuid") or f"{path}:{line_no}"))
                            if identity not in seen_events:
                                seen_events.add(identity)
                                row["events"]["request_interrupted_by_user"] += 1
                        elif isinstance(content, list):
                            for block in content:
                                if isinstance(block, dict) and block.get("type") == "tool_result":
                                    identity = (row["session_id"], str(block.get("tool_use_id") or f"{path}:{line_no}"))
                                    if identity not in seen_tool_outputs:
                                        seen_tool_outputs.add(identity)
                                        tool_output(row, block.get("content") or "")
                    elif current and kind == "system":
                        subtype = str(event.get("subtype") or "")
                        if subtype in ("api_error", "model_refusal", "model_refusal_no_fallback", "compact_boundary"):
                            identity = (row["session_id"], subtype, str(event.get("uuid") or f"{path}:{line_no}"))
                            if identity not in seen_events:
                                seen_events.add(identity)
                                row["events"][subtype] += 1
        except (OSError, UnicodeError) as error:
            coverage["read_errors"].append({"source": str(path), "error": str(error)[:200]})
            file_evidence_gaps["read_errors"] += 1
        else:
            coverage["files_scanned"] += 1
        if native_pending:
            record_approval(native_pending.review, native_pending.when, native_pending.observation(closed=False))
        row["in_window"] = session_in_window
        if provider == "codex" and file_evidence_gaps:
            gaps = evidence_gaps_by_session[owner_id] if owner_id else unattributed_evidence_gaps
            gaps.update(file_evidence_gaps)
        if first_observed is not None and last_observed is not None:
            session_key = (provider, row["session_id"])
            first, last = observed_spans.get(session_key, (first_observed, last_observed))
            observed_spans[session_key] = (min(first, first_observed), max(last, last_observed))
    if claude_messages:
        # A later partial block can be scanned before its in-window archive copy.
        eligible_ids = claude_messages.keys()
        for path, ids in late_claude_ids.items():
            if ids.isdisjoint(eligible_ids):
                continue
            try:
                for _line_no, line in jsonl_lines(path):
                    try:
                        event = json.loads(line)
                    except (ValueError, TypeError):
                        continue
                    if not isinstance(event, dict) or event.get("type") != "assistant":
                        continue
                    when = timestamp(event.get("timestamp"))
                    if when is None or when < end:
                        continue
                    message = event.get("message")
                    if not isinstance(message, dict) or not isinstance(message.get("usage"), dict):
                        continue
                    key = str(message.get("id") or event.get("uuid") or "")
                    existing = claude_messages.get(key)
                    if existing is None:
                        continue
                    earliest, owner, prior, first_line, metadata = existing
                    normalized = claude_usage(message["usage"])
                    combined = {field: max(prior[field], normalized[field]) for field in FIELDS}
                    combined["input"] = combined["uncached"] + combined["cached"] + combined["cache_write"]
                    combined["total"] = combined["input"] + combined["output"]
                    claude_messages[key] = (earliest, owner, combined, first_line, metadata)
            except (OSError, UnicodeError) as error:
                coverage["read_errors"].append({"source": str(path), "error": str(error)[:200]})
    for when, row, usage, line_no, metadata, turn_id in codex_responses.values():
        if in_window(when, start, end):
            if turn_id in excluded:
                exclusions["excluded_modern_usage_records"] += 1
                continue
            if excluded and turn_id == "unknown":
                exclusions["unattributed_modern_usage_records"] += 1
            add_usage(row["tokens"], usage)
            usage_items.append((when, row, usage, metadata))
            coverage["modern_usage_records"] += 1
            row["usage_records"] += 1
            row["first_line"] = row["first_line"] or line_no
            if metadata["role"] == "guardian" and turn_id != "unknown":
                add_usage(guardian_usage.setdefault((row["session_id"], turn_id), blank_usage()), usage)
    previous_legacy: dict[str, dict[str, int]] = {
        session_id: baseline[2] for session_id, baseline in legacy_baselines.items()
    }
    for when, row, observed, line_no, metadata, turn_id, signature, event_id in sorted(
        legacy_records, key=lambda item: (item[1]["session_id"], item[0], item[3])
    ):
        identity = (row["session_id"], turn_id, when, signature, event_id)
        if identity in seen_legacy:
            continue
        seen_legacy.add(identity)
        previous = previous_legacy.get(row["session_id"])
        if previous is None or observed["total"] < previous["total"]:
            usage = observed
        else:
            usage = {field: max(0, observed[field] - previous[field]) for field in FIELDS}
        previous_legacy[row["session_id"]] = observed
        if in_window(when, start, end) and usage["total"] and (row["session_id"], turn_id) not in modern_turns:
            if turn_id in excluded:
                exclusions["excluded_legacy_usage_records"] += 1
                continue
            if excluded and turn_id == "unknown":
                exclusions["unattributed_legacy_usage_records"] += 1
            add_usage(row["tokens"], usage)
            usage_items.append((when, row, usage, metadata))
            coverage["legacy_usage_records"] += 1
            row["usage_records"] += 1
            row["first_line"] = row["first_line"] or line_no
            if metadata["role"] == "guardian" and turn_id != "unknown":
                add_usage(guardian_usage.setdefault((row["session_id"], turn_id), blank_usage()), usage)
    for when, row, usage, line_no, metadata in claude_messages.values():
        if in_window(when, start, end):
            add_usage(row["tokens"], usage)
            usage_items.append((when, row, usage, metadata))
            coverage["claude_usage_messages"] += 1
            row["usage_records"] += 1
            row["first_line"] = row["first_line"] or line_no
    groups: dict[str, dict[str, dict[str, int]]] = {dimension: defaultdict(blank_usage)
                                                    for dimension in (*DIMENSIONS, "model_effort")}
    subagents_with_usage: set[str] = set()
    event_counts: Counter[str] = Counter()
    calls: Counter[str] = Counter()
    output_proxy = {"count": 0, "bytes": 0, "large_count": 0, "truncation_marker_count": 0}
    for when, row, usage, metadata in usage_items:
        metadata = {**metadata, "model_effort": f"{metadata['model']} / {metadata['effort']}"}
        if row["provider"] == "codex":
            if metadata["role"] == "subagent":
                subagents_with_usage.add(row["session_id"])
            first_usage = first_usage_models.get(row["session_id"])
            if first_usage is None or when < first_usage[0]:
                first_usage_models[row["session_id"]] = (when, metadata["model_effort"])
        for dimension in groups:
            add_usage(groups[dimension][metadata[dimension]], usage)
            bucket = row["usage_breakdown"].setdefault(dimension, {}).setdefault(metadata[dimension], blank_usage())
            add_usage(bucket, usage)
    for row in rows:
        event_counts.update(row["events"])
        calls.update(row["tool_calls"])
        for key in output_proxy:
            output_proxy[key] += row["tool_output_proxy"][key]
    totals = blank_usage()
    for usage in groups["provider"].values():
        add_usage(totals, usage)
    def compact_row(row: dict[str, Any]) -> dict[str, Any]:
        span = observed_spans.get((row["provider"], row["session_id"]))
        task_event = last_task_events.get(row["session_id"]) if row["provider"] == "codex" else None
        first_usage = first_usage_models.get(row["session_id"]) if row["provider"] == "codex" else None
        return {**row, "events": dict(row["events"]), "tool_calls": dict(row["tool_calls"]),
                "observed_event_span": {"first": span[0].isoformat(), "last": span[1].isoformat()} if span else None,
                "last_observed_task_event": task_event[2] if task_event else None,
                "first_observed_usage_model_effort": first_usage[1] if first_usage else None,
                "last_observed_model": row["model"], "last_observed_project": row["project"],
                "last_observed_role": row["role"]}
    sessions = {(row["provider"], row["session_id"]) for row in rows if row["in_window"]}
    known_sessions = {(row["provider"], row["session_id"]) for row in rows if row["in_window"] and row["usage_records"]}
    coverage["sessions_in_window"] = len(sessions)
    coverage["sessions_by_provider"] = dict(Counter(provider for provider, _ in sessions))
    coverage["sessions_with_known_usage"] = len(known_sessions)
    coverage["sessions_without_known_usage"] = coverage["sessions_in_window"] - coverage["sessions_with_known_usage"]
    parent_reviews: dict[tuple[str, str], dict[str, Any]] = {}
    unlinked_reviews = 0
    for review, usage in guardian_usage.items():
        links = approval_parent_links.get(review, set())
        parent_id = next(iter(links)) if len(links) == 1 else None
        parent = turn_projects.get(parent_id) if parent_id else None
        if not parent:
            unlinked_reviews += 1
            continue
        thread_id, project = parent
        parent_key = (thread_id, parent_id)
        parent_row = parent_reviews.setdefault(parent_key, {
            "parent_turn_id": parent_id, "parent_session_id": thread_id, "project": project,
            "review_turns": 0, "escalation_call_signals": escalation_signals[parent_key], "review_tokens": blank_usage(),
        })
        parent_row["review_turns"] += 1
        add_usage(parent_row["review_tokens"], usage)
    parents_with_incomplete_reviews: set[str] = set()
    for review, links in approval_parent_links.items():
        if len(links) != 1:
            continue
        parent_turn = next(iter(links))
        parent = turn_projects.get(parent_turn)
        if not parent:
            continue
        terminal = review_terminals.get(review)
        if (review not in guardian_usage or review in guardian_usage_outside
                or not in_window(approval_starts.get(review), start, end) or not in_window(terminal, start, end)
                or evidence_gaps_by_session.get(review[0])):
            parents_with_incomplete_reviews.add(parent[0])
    approval_by_parent: dict[tuple[str, str], dict[str, Any]] = {}
    approval_by_project: dict[str, dict[str, Any]] = defaultdict(approval_metrics)
    approval_coverage = approval_metrics()
    seen_actions_by_parent: dict[tuple[str, str], set[bytes]] = defaultdict(set)
    review_keys = approval_starts.keys() | approval_observations.keys() | guardian_usage.keys() | review_terminals.keys()
    for review in sorted(review_keys, key=lambda key: (min(approval_observations.get(key, {}).values(), default=end), key)):
        observations = approval_observations.get(review, {})
        observed_in_window = any(in_window(when, start, end) for when in observations.values())
        if (not observed_in_window and not in_window(approval_starts.get(review), start, end) and review not in guardian_usage
                and review not in review_terminals_in_window):
            continue
        links = approval_parent_links.get(review, set())
        parent_turn = next(iter(links)) if len(links) == 1 else None
        parent = turn_projects.get(parent_turn) if parent_turn else None
        project = parent[1] if parent else "unknown"
        buckets = [approval_coverage, approval_by_project[project]]
        parent_key = None
        if parent and parent_turn:
            parent_key = (parent[0], parent_turn)
            buckets.append(approval_by_parent.setdefault(parent_key, {
                "parent_session_id": parent[0], "parent_turn_id": parent_turn, "project": project, **approval_metrics(),
            }))
        status = "missing"
        repeat = False
        category = None
        if observed_in_window:
            if len(observations) != 1 or any(item[0] == "conflict" for item in observations):
                status = "conflicting"
            else:
                status, digest, category = next(iter(observations))
                if parent_key and status == "parsed" and digest is not None:
                    actions = seen_actions_by_parent[parent_key]
                    repeat = digest in actions
                    actions.add(digest)
        elif observations:
            status = "outside_window"
        usage = guardian_usage.get(review)
        fresh = max(0, usage["input"] - usage["cached"]) + usage["output"] if usage else 0
        incomplete = (usage is None or review in guardian_usage_outside
                      or not in_window(approval_starts.get(review), start, end)
                      or not in_window(review_terminals.get(review), start, end)
                      or bool(evidence_gaps_by_session.get(review[0])))
        for bucket in buckets:
            bucket["review_turns_observed"] += 1
            bucket["requests_observed"] += int(observed_in_window)
            bucket[f"{status}_requests"] += 1
            bucket["unlinked_review_turns"] += int(parent is None)
            bucket["conflicting_parent_links"] += int(len(links) > 1)
            bucket["repeat_candidate_requests"] += int(repeat)
            bucket["review_turns_with_usage"] += int(usage is not None)
            bucket["review_turns_with_incomplete_usage"] += int(incomplete)
            bucket["review_fresh_tokens"] += fresh
            bucket["parsed_review_fresh_tokens"] += fresh if status == "parsed" else 0
            bucket["repeat_candidate_review_fresh_tokens"] += fresh if repeat else 0
            if category:
                bucket["categories"][category] += 1
                bucket["category_review_fresh_tokens"][category] += fresh
                if repeat:
                    bucket["repeat_candidate_categories"][category] += 1
    for metrics in waits.values():
        metrics["unmatched_calls"] = metrics["eligible_calls"] - metrics["matched_results"]
    unlinked_subagents = subagents_with_usage - {child for _, child in subagent_links}
    if unlinked_subagents:
        unattributed_evidence_gaps["subagent_sessions_without_parent"] = len(unlinked_subagents)
    return {"window": {"start": start.isoformat(), "end_exclusive": end.isoformat()},
            "audit_version": {"schema": 2, "implementation_sha256": implementation_sha256},
            "exclusions": exclusions,
            "coverage": coverage, "tokens": totals,
            "metric_definitions": {"uncached": "input excluding cached reads and cache writes; Claude input includes all three categories",
                                   "reasoning": "subset of output, not additional tokens",
                                   "session_model_project_role": "last observed metadata; use usage_breakdown for token attribution",
                                   "observed_event_span": "first and last owned events across discovered copies, including outside the audit window",
                                   "last_observed_task_event": "latest owned Codex task start, completion, or abort across discovered copies",
                                   "first_observed_usage_model_effort": "model and effort of the earliest counted Codex usage in the window",
                                   "workflow_wait": "matched in-window tool calls and results, with explicit target and running state",
                                   "workflow_approval": "parent turn attribution; escalation signals are not per-action review links",
                                   "workflow_approval_requests": "one observed guardian review turn per key; marked requests classified by structured action and conservative command prefix or exact shape; repeated exact actions within the same linked parent are candidates only, ignoring justification; in-window review fresh tokens are input minus cached reads plus output; categories do not establish permissions, safety, or avoidability",
                                   "turn_exclusions": "explicit Codex turn IDs and uniquely linked guardian review descendants; cumulative counters retain baselines, usage records without identified turns remain included and counted; ordinary subagents and Claude are not expanded; excluded_events counts observed event copies, usage records are deduplicated; coverage and last metadata may include excluded evidence",
                                   "tool_output_proxy": "UTF-8 bytes of serialized locally recorded output, including image payloads"},
            "groups": {dimension: dict(sorted(values.items())) for dimension, values in groups.items()},
            "event_counts": dict(event_counts), "tool_calls": dict(calls),
            "tool_output_proxy": output_proxy,
            "workflow": {"waiting_by_project": dict(waits), "approval_reviews_unlinked": unlinked_reviews,
                         "approval_request_coverage": approval_coverage,
                         "approval_requests_by_project": dict(approval_by_project),
                         "approval_requests_by_parent": sorted(approval_by_parent.values(), key=lambda item: (
                             -item["review_fresh_tokens"], item["parent_turn_id"], item["parent_session_id"])),
                         "approval_reviews_incomplete_parent_sessions": sorted(parents_with_incomplete_reviews),
                         "codex_subagent_links": [
                             {"parent_session_id": parent, "child_session_id": child}
                             for parent, child in sorted(subagent_links)
                         ],
                         "codex_evidence_gaps_by_session": dict(evidence_gaps_by_session),
                         "codex_unattributed_evidence_gaps": dict(unattributed_evidence_gaps),
                         "approval_reviews_by_parent": sorted(parent_reviews.values(), key=lambda parent: (
                             -(parent["review_tokens"]["input"] - parent["review_tokens"]["cached"]
                               + parent["review_tokens"]["output"]), parent["parent_turn_id"]))},
            "sessions": [compact_row(row) for row in rows if row["in_window"]],
            "top_sessions": [compact_row(row) for row in sorted(rows, key=lambda item: item["tokens"]["total"], reverse=True)[:15]
                             if row["usage_records"] or row["events"]]}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--start", required=True, help="timezone-aware ISO timestamp, inclusive")
    parser.add_argument("--end", required=True, help="timezone-aware ISO timestamp, exclusive")
    parser.add_argument("--codex-root", type=Path, default=Path.home() / ".codex")
    parser.add_argument("--claude-root", type=Path, default=Path.home() / ".claude")
    parser.add_argument("--output", type=Path, help="write JSON to this local path")
    parser.add_argument("--exclude-codex-turn", action="append", default=[], metavar="ID", help="exclude an exact Codex turn and uniquely linked guardian reviews")
    arguments = parser.parse_args()
    start, end = timestamp(arguments.start), timestamp(arguments.end)
    if start is None or end is None or start >= end:
        parser.error("--start and --end must be timezone-aware ISO timestamps with start < end")
    if any(not identifier(turn) or turn == "unknown" for turn in arguments.exclude_codex_turn):
        parser.error("--exclude-codex-turn requires a nonempty, identified turn ID")
    result = audit(start, end, arguments.codex_root, arguments.claude_root, set(arguments.exclude_codex_turn))
    rendered = json.dumps(result, ensure_ascii=False, indent=2, sort_keys=True) + "\n"
    if arguments.output:
        arguments.output.parent.mkdir(parents=True, exist_ok=True)
        temporary = None
        try:
            with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=arguments.output.parent,
                                             prefix=".session-audit-", suffix=".tmp", delete=False) as output:
                temporary = Path(output.name)
                os.fchmod(output.fileno(), 0o600)
                output.write(rendered)
                output.flush()
                os.fsync(output.fileno())
            os.replace(temporary, arguments.output)
        finally:
            if temporary is not None:
                temporary.unlink(missing_ok=True)
    else:
        sys.stdout.write(rendered)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
