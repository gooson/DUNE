#!/usr/bin/env python3
"""Compare two disjoint, equal-length canonical session audit windows.

Results describe observed activity. A window comparison does not establish
causal savings, billed cost, task equivalence, or verification quality.
"""
from __future__ import annotations

import argparse
from collections import Counter, defaultdict
from datetime import datetime, timezone
import json
from pathlib import Path
import re
from typing import Any


TOKEN_FIELDS = ("input", "cached", "output", "total")
TASK_EVENTS = ("task_started", "task_complete", "turn_aborted", "compacted")
ROLES = ("root", "subagent", "guardian", "unknown", "unattributed")
WAIT_FIELDS = ("eligible_calls", "matched_results", "unmatched_calls", "unknown_results",
               "unclassified_process_wrapper_calls", "running_results", "unchanged_running_results",
               "completed_results", "failed_results", "timeout_results")
COVERAGE_FIELDS = ("files_discovered", "files_scanned", "malformed_lines", "events_without_timestamp",
                   "usage_events_without_timestamp", "usage_missing_response_id", "usage_without_supported_fields",
                   "codex_foreign_usage_records", "untimed_approval_request_messages",
                   "approval_request_messages_without_turn")
REQUEST_FIELDS = ("review_turns_observed", "requests_observed", "parsed_requests", "unparsed_requests",
                  "conflicting_requests", "missing_requests", "outside_window_requests", "unlinked_review_turns",
                  "conflicting_parent_links", "repeat_candidate_requests",
                  "review_turns_with_usage", "review_turns_with_incomplete_usage", "review_fresh_tokens", "parsed_review_fresh_tokens",
                  "repeat_candidate_review_fresh_tokens")
REQUEST_CATEGORIES = ("exec_simple_read_candidate", "exec_git_remote_read", "exec_git", "exec_xcode_simulator",
                      "exec_script", "exec_other", "mcp_tool_call", "apply_patch", "write_stdin", "other_tool",
                      "native_agent_spawn", "native_agent_followup", "native_agent_message")
MODEL_EFFORT_LABEL = re.compile(r"[a-zA-Z0-9_.-]+ / [a-zA-Z0-9_.-]+")
EXCLUSION_COUNT_FIELDS = ("excluded_events", "excluded_modern_usage_records", "excluded_legacy_usage_records",
                          "unattributed_legacy_usage_records", "unattributed_modern_usage_records",
                          "expansion_read_errors", "ambiguous_guardian_turns")
EXCLUSION_GAP_FIELDS = ("unattributed_legacy_usage_records", "unattributed_modern_usage_records",
                        "expansion_read_errors", "ambiguous_guardian_turns")


def mapping(value: Any, name: str) -> dict:
    if not isinstance(value, dict):
        raise ValueError(f"{name} must be an object")
    return value


def rows(value: Any, name: str) -> list:
    if not isinstance(value, list):
        raise ValueError(f"{name} must be an array")
    return value


def count(value: Any, name: str) -> int:
    if type(value) is not int or value < 0:
        raise ValueError(f"{name} must be a nonnegative integer")
    return value


def optional_count(data: dict, name: str) -> int | None:
    return count(data[name], name) if name in data else None


def ratio(numerator: int | float, denominator: int | float) -> float | None:
    return numerator / denominator if denominator else None


def token_counts(value: Any) -> Counter:
    value = mapping(value, "tokens")
    result = Counter({key: count(value.get(key), key) for key in TOKEN_FIELDS})
    if result["cached"] > result["input"]:
        raise ValueError("cached input exceeds input tokens")
    return result


def fresh(tokens: Counter) -> int:
    return tokens["input"] - tokens["cached"] + tokens["output"]


def token_summary(tokens: Counter, turns: int) -> dict:
    return {**{key: tokens[key] for key in TOKEN_FIELDS}, "fresh_input": tokens["input"] - tokens["cached"],
            "fresh_tokens": fresh(tokens), "cache_read_rate": ratio(tokens["cached"], tokens["input"]),
            "fresh_tokens_per_root_completed_turn": ratio(fresh(tokens), turns),
            "total_tokens_per_root_completed_turn": ratio(tokens["total"], turns)}


def breakdown(row: dict, dimension: str, total: Counter) -> dict[str, Counter]:
    usage = mapping(row.get("usage_breakdown"), "usage_breakdown")
    groups = mapping(usage.get(dimension), "usage breakdown dimension")
    values = {name: token_counts(tokens) for name, tokens in groups.items()}
    if any(sum(tokens[key] for tokens in values.values()) != total[key] for key in TOKEN_FIELDS):
        raise ValueError("usage breakdown does not reconcile with session totals")
    return values


def window(audit: dict) -> tuple[datetime, datetime]:
    data = mapping(audit.get("window"), "window")
    try:
        start, end = (datetime.fromisoformat(data[key].replace("Z", "+00:00"))
                      for key in ("start", "end_exclusive"))
        if start.tzinfo is None or end.tzinfo is None or start >= end:
            raise ValueError
    except (KeyError, AttributeError, TypeError, ValueError):
        raise ValueError("audit window must have ordered timezone-aware bounds") from None
    return start.astimezone(timezone.utc), end.astimezone(timezone.utc)


def audit_version(audit: dict) -> dict | None:
    value = audit.get("audit_version")
    if value is None:
        return None
    version = mapping(value, "audit_version")
    schema = count(version.get("schema"), "audit_version.schema")
    checksum = version.get("implementation_sha256")
    if schema == 0 or not isinstance(checksum, str) or not re.fullmatch(r"[0-9a-fA-F]{64}", checksum):
        raise ValueError("invalid audit version")
    return {"schema": schema, "implementation_sha256": checksum.lower()}


def exclusion_summary(audit: dict, version: dict | None) -> dict | None:
    value = audit.get("exclusions")
    if value is None:
        return None
    details = mapping(value, "exclusions")
    def turn_count(field: str) -> int:
        turn_ids = rows(details.get(field), field)
        if any(not isinstance(turn_id, str) or not turn_id for turn_id in turn_ids):
            raise ValueError("invalid excluded turn identity")
        if len(set(turn_ids)) != len(turn_ids):
            raise ValueError("duplicate excluded turn identity")
        return len(turn_ids)
    requested = turn_count("requested_codex_turn_ids")
    guardian = turn_count("guardian_codex_turn_ids")
    if guardian and not requested:
        raise ValueError("expanded guardian exclusions require requested turns")
    accounting = {field: optional_count(details, field) for field in EXCLUSION_COUNT_FIELDS}
    mode = ("explicit_codex_turns_and_linked_guardians" if requested else "none") if (
        version is not None and version["schema"] == 2) else None
    # Each audit can exclude different exact turn IDs. Assess the filter mode,
    # and report its observed accounting separately from scan coverage.
    coverage_values = [accounting[field] for field in EXCLUSION_GAP_FIELDS]
    if any(value for value in coverage_values if value is not None):
        coverage_status = "incomplete"
    elif mode is None or any(value is None for value in accounting.values()):
        coverage_status = "unknown"
    else:
        coverage_status = "no_reported_gaps"
    return {"mode": mode, "requested_codex_turns": requested, "expanded_guardian_codex_turns": guardian,
            **accounting, "coverage_status": coverage_status}


def match_status(before: Any, after: Any) -> str:
    if before is None or after is None:
        return "unknown"
    return "match" if before == after else "mismatch"


def coverage_summary(audit: dict, all_rows: list[dict]) -> dict:
    coverage = mapping(audit.get("coverage"), "coverage")
    read_errors = rows(coverage.get("read_errors"), "coverage.read_errors")
    counts = {key: optional_count(coverage, key) for key in COVERAGE_FIELDS}
    discovered, scanned = counts["files_discovered"], counts["files_scanned"]
    if discovered is not None and scanned is not None and scanned > discovered:
        raise ValueError("scanned files exceed discovered files")
    identities = set()
    known = set()
    for row in all_rows:
        session_id, provider = row.get("session_id"), row.get("provider")
        if not isinstance(session_id, str) or not session_id or provider not in ("codex", "claude"):
            raise ValueError("invalid audit session identity")
        identity = (provider, session_id)
        identities.add(identity)
        if count(row.get("usage_records"), "usage_records"):
            known.add(identity)
    for key, expected in (("sessions_in_window", len(identities)), ("sessions_with_known_usage", len(known)),
                          ("sessions_without_known_usage", len(identities - known))):
        reported = optional_count(coverage, key)
        if reported is not None and reported != expected:
            raise ValueError("coverage session counts do not reconcile")
        counts[key] = expected
    gaps = ("malformed_lines", "usage_events_without_timestamp", "usage_missing_response_id",
            "usage_without_supported_fields", "codex_foreign_usage_records", "events_without_timestamp")
    if "sessions_by_provider" in coverage:
        providers = mapping(coverage["sessions_by_provider"], "coverage sessions_by_provider")
        expected = Counter(provider for provider, _ in identities)
        if any(count(providers.get(provider, 0), "sessions by provider") != expected[provider]
               for provider in providers.keys() | expected.keys()):
            raise ValueError("coverage provider session counts do not reconcile")
    scan_complete = (not read_errors and discovered is not None and scanned == discovered
                     and all(counts[key] == 0 for key in gaps)
                     and all(counts[key] in (None, 0) for key in ("untimed_approval_request_messages",
                                                                 "approval_request_messages_without_turn")))
    return {**counts, "read_error_count": len(read_errors), "scan_complete": scan_complete}


def approval_request_summary(data: Any) -> dict:
    data = mapping(data, "approval request metrics")
    counts = {key: count(data.get(key, 0), key) for key in REQUEST_FIELDS}
    for field in ("categories", "category_review_fresh_tokens", "repeat_candidate_categories"):
        categories = data.get(field)
        if categories is None:
            counts[field] = None
            continue
        categories = mapping(categories, "approval request categories")
        counts[field] = {key: count(categories.get(key, 0), key) for key in REQUEST_CATEGORIES}
        counts[field]["unrecognized_category"] = sum(count(value, "unrecognized category")
                                                       for key, value in categories.items()
                                                       if key not in REQUEST_CATEGORIES)
    if (counts["parsed_requests"] + counts["unparsed_requests"] + counts["conflicting_requests"]
            != counts["requests_observed"] or counts["requests_observed"] + counts["missing_requests"]
            + counts["outside_window_requests"] != counts["review_turns_observed"]
            or counts["repeat_candidate_requests"] > counts["parsed_requests"]
            or counts["repeat_candidate_review_fresh_tokens"] > counts["parsed_review_fresh_tokens"]
            or counts["parsed_review_fresh_tokens"] > counts["review_fresh_tokens"]
            or (counts["categories"] is not None
                and sum(counts["categories"].values()) > counts["parsed_requests"])
            or (counts["category_review_fresh_tokens"] is not None
                and sum(counts["category_review_fresh_tokens"].values()) > counts["parsed_review_fresh_tokens"])
            or (counts["repeat_candidate_categories"] is not None
                and sum(counts["repeat_candidate_categories"].values()) > counts["repeat_candidate_requests"])):
        raise ValueError("approval request metrics do not reconcile")
    return counts


def workflow_summary(workflow: dict, project: str, turns: int, guardian: Counter,
                     selected_sessions: set[str], guardian_completed: int) -> dict:
    wait_projects = mapping(workflow.get("waiting_by_project"), "waiting_by_project")
    wait = mapping(wait_projects.get(project, {}), "project wait metrics")
    wait_counts = {key: count(wait.get(key, 0), key) for key in WAIT_FIELDS}
    matched = wait_counts["matched_results"]
    if (matched + wait_counts["unmatched_calls"] != wait_counts["eligible_calls"]
            or sum(wait_counts[key] for key in ("unknown_results", "running_results", "completed_results",
                                               "failed_results", "timeout_results")) != matched
            or wait_counts["unchanged_running_results"] > wait_counts["running_results"]):
        raise ValueError("wait counts do not reconcile")
    linked_reviews = 0
    linked_usage = Counter()
    parent_turns = set()
    for row in rows(workflow.get("approval_reviews_by_parent"), "approval_reviews_by_parent"):
        row = mapping(row, "approval review")
        if row.get("project") != project:
            continue
        identity = (row.get("parent_session_id"), row.get("parent_turn_id"))
        if not all(isinstance(part, str) and part for part in identity) or identity in parent_turns:
            raise ValueError("invalid or duplicate approval review parent turn")
        parent_turns.add(identity)
        linked_reviews += count(row.get("review_turns"), "review_turns")
        linked_usage.update(token_counts(row.get("review_tokens")))
    incomplete = workflow.get("approval_reviews_incomplete_parent_sessions")
    incomplete_count = (len(set(rows(incomplete, "incomplete review parents")) & selected_sessions)
                        if incomplete is not None else None)
    gaps = workflow.get("codex_evidence_gaps_by_session")
    affected_sessions = (sum(1 for session, values in mapping(gaps, "evidence gaps").items()
                             if session in selected_sessions and values) if gaps is not None else None)
    unattributed = workflow.get("codex_unattributed_evidence_gaps")
    unattributed_count = (sum(count(value, "unattributed evidence gap") for value
                              in mapping(unattributed, "unattributed evidence gaps").values())
                          if unattributed is not None else None)
    approvals = {"parent_linked_review_turns": linked_reviews, "parent_linked_parent_turns": len(parent_turns),
                 "parent_linked_fresh_tokens": fresh(linked_usage), "guardian_completed_turns": guardian_completed,
                 "average_fresh_tokens_per_linked_review": ratio(fresh(linked_usage), linked_reviews),
                 "parent_linked_guardian_fresh_token_ratio": ratio(fresh(linked_usage), fresh(guardian)),
                 "parent_linked_reviews_per_root_completed_turn": ratio(linked_reviews, turns),
                 "global_unlinked_review_turns": optional_count(workflow, "approval_reviews_unlinked"),
                 "selected_incomplete_parent_sessions": incomplete_count}
    request_projects = workflow.get("approval_requests_by_project")
    requests = None
    if request_projects is not None:
        projects = mapping(request_projects, "approval requests")
        requests = approval_request_summary(projects.get(project, {}))
        requests["repeat_candidates_per_root_completed_turn"] = ratio(requests["repeat_candidate_requests"], turns)
    global_request_data = workflow.get("approval_request_coverage")
    global_requests = approval_request_summary(global_request_data) if global_request_data is not None else None
    return {"wait": {**wait_counts, "unchanged_running_results_per_root_completed_turn":
                     ratio(wait_counts["unchanged_running_results"], turns),
                     "eligible_calls_per_root_completed_turn": ratio(wait_counts["eligible_calls"], turns),
                     "matched_result_rate": ratio(matched, wait_counts["eligible_calls"])},
            "guardian_reviews": approvals, "approval_requests": requests,
            "global_approval_request_coverage": global_requests,
            "selected_sessions_with_codex_evidence_gaps": affected_sessions,
            "global_codex_unattributed_evidence_gaps": unattributed_count}


def summarize(audit: dict, project: str, provider: str) -> dict:
    sessions = [mapping(row, "session") for row in rows(audit.get("sessions"), "sessions")]
    coverage = coverage_summary(audit, sessions)
    total = Counter()
    roles = defaultdict(Counter)
    events = defaultdict(Counter)
    models = Counter()
    model_missing = 0
    selected_sessions, known_sessions, root_sessions, root_known = set(), set(), set(), set()
    ambiguous_role_rows = ambiguous_event_rows = 0
    for row in sessions:
        if row["provider"] != provider:
            continue
        usage = token_counts(row.get("tokens"))
        projects = breakdown(row, "project", usage)
        row_roles = breakdown(row, "role", usage)
        last_project, last_role = row.get("project"), row.get("role")
        if project not in projects and last_project != project:
            continue
        session_id = row["session_id"]
        selected_sessions.add(session_id)
        if project in projects:
            selected = projects[project]
            total.update(selected)
            if row["usage_records"]:
                known_sessions.add(session_id)
            # Independent marginals permit joint attribution if either dimension
            # is constant. Neither the final metadata nor a proportional split
            # can recover the joint distribution when both vary.
            if len(projects) == 1:
                allocated = row_roles
            elif len(row_roles) == 1:
                allocated = {next(iter(row_roles)): selected}
            else:
                allocated = {"unattributed": selected}
                ambiguous_role_rows += 1
            for role, tokens in allocated.items():
                roles[role if role in ROLES else "unknown"].update(tokens)
            root_usage = allocated.get("root")
            if root_usage is not None:
                root_known.add(session_id)
                model_groups = breakdown(row, "model_effort", usage)
                if len(projects) == len(row_roles) == 1:
                    root_models = model_groups
                elif len(model_groups) == 1:
                    root_models = {next(iter(model_groups)): root_usage}
                else:
                    root_models = {}
                    model_missing += fresh(root_usage)
                for model, tokens in root_models.items():
                    label = model if MODEL_EFFORT_LABEL.fullmatch(model) else "unknown / unknown"
                    models[label] += fresh(tokens)
        # Task events use final session metadata because the audit contains no
        # event-level project/role cross-tab. Exclude known ambiguous rows.
        if len(projects) > 1 or len(row_roles) > 1 or (projects and last_project not in projects) or (
                row_roles and last_role not in row_roles):
            ambiguous_event_rows += 1
            continue
        if last_project == project:
            role = last_role if last_role in ROLES else "unknown"
            row_events = mapping(row.get("events"), "events")
            for key in TASK_EVENTS:
                events[role][key] += count(row_events.get(key, 0), key)
            if role == "root":
                root_sessions.add(session_id)
    turns = events["root"]["task_complete"]
    metrics = token_summary(total, turns)
    role_metrics = {role: token_summary(roles[role], turns) for role in ROLES}
    task_fresh = fresh(roles["root"]) + fresh(roles["subagent"])
    coverage.update({"selected_sessions": len(selected_sessions),
                     "selected_sessions_without_known_usage": len(selected_sessions - known_sessions),
                     "root_sessions": len(root_sessions | root_known),
                     "root_sessions_without_known_usage": len(root_sessions - root_known),
                     "ambiguous_project_role_usage_rows": ambiguous_role_rows,
                     "excluded_ambiguous_event_rows": ambiguous_event_rows,
                     "root_fresh_tokens_without_joint_model_effort": model_missing})
    workflow = (workflow_summary(mapping(audit.get("workflow"), "workflow"), project, turns,
                                 roles["guardian"], selected_sessions, events["guardian"]["task_complete"])
                if provider == "codex" else None)
    start, end = window(audit)
    version = audit_version(audit)
    return {"window": {"start": start.isoformat(), "end_exclusive": end.isoformat()},
            "audit_version": version, "exclusions": exclusion_summary(audit, version),
            "coverage": coverage, "tokens": metrics, "roles": role_metrics,
            "root_events": {key: events["root"][key] for key in TASK_EVENTS},
            "root_and_subagent_fresh_tokens": task_fresh,
            "root_and_subagent_fresh_tokens_per_root_completed_turn": ratio(task_fresh, turns),
            "root_fresh_tokens_by_model_effort": dict(sorted(models.items())), "workflow": workflow}


def differences(before: Any, after: Any) -> dict | None:
    if isinstance(before, dict) and isinstance(after, dict):
        changes = {key: delta for key in sorted(before.keys() | after.keys())
                   if (delta := differences(before.get(key), after.get(key))) is not None}
        return changes or None
    if type(before) in (int, float) and type(after) in (int, float) and before != after:
        return {"delta": after - before, "relative_change": ratio(after - before, before)}
    return None


def compare(before: Any, after: Any, project: str = "DUNE", provider: str = "codex") -> dict:
    before, after = mapping(before, "before audit"), mapping(after, "after audit")
    start, end = window(before)
    next_start, next_end = window(after)
    if end > next_start:
        raise ValueError("before and after windows must be chronological and disjoint")
    duration = end - start
    if duration != next_end - next_start:
        raise ValueError("audit windows must have equal duration")
    if provider not in ("codex", "claude") or not isinstance(project, str) or not project:
        raise ValueError("invalid project or provider")
    first, second = summarize(before, project, provider), summarize(after, project, provider)
    # Model combinations can enter or leave usage between windows. Zero means
    # no attributed tokens for that combination, with any missing joint data
    # reported separately under coverage.
    models = first["root_fresh_tokens_by_model_effort"].keys() | second["root_fresh_tokens_by_model_effort"].keys()
    for label in sorted(models):
        first["root_fresh_tokens_by_model_effort"].setdefault(label, 0)
        second["root_fresh_tokens_by_model_effort"].setdefault(label, 0)
    first_exclusions, second_exclusions = first["exclusions"] or {}, second["exclusions"] or {}
    first_ids = set(before["exclusions"]["requested_codex_turn_ids"]) if first["exclusions"] is not None else None
    second_ids = set(after["exclusions"]["requested_codex_turn_ids"]) if second["exclusions"] is not None else None
    comparability = {
        "audit_version_status": match_status(first["audit_version"], second["audit_version"]),
        "exclusion_mode_status": match_status(first_exclusions.get("mode"), second_exclusions.get("mode")),
        "exclusion_selection_status": match_status(first_ids, second_ids),
        "exclusion_coverage_before": first_exclusions.get("coverage_status", "unknown"),
        "exclusion_coverage_after": second_exclusions.get("coverage_status", "unknown"),
    }
    # Schema identifiers are provenance, not numeric performance metrics.
    numeric_changes = differences({key: value for key, value in first.items() if key != "audit_version"},
                                  {key: value for key, value in second.items() if key != "audit_version"})
    return {"project": project, "provider": provider, "duration_seconds": duration.total_seconds(),
            "interpretation": "descriptive_observation", "comparability": comparability,
            "event_attribution": "last_observed_metadata_excluding_known_ambiguous_rows",
            "guardian_review_attribution": "parent_project_linked_usage; guardian lifecycle counts are separate",
            "before": first, "after": second, "changes": numeric_changes or {}}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--before", required=True, type=Path, help="earlier canonical audit JSON")
    parser.add_argument("--after", required=True, type=Path, help="later canonical audit JSON")
    parser.add_argument("--project", default="DUNE")
    parser.add_argument("--provider", default="codex", choices=("codex", "claude"))
    args = parser.parse_args()
    try:
        with args.before.open(encoding="utf-8") as before, args.after.open(encoding="utf-8") as after:
            result = compare(json.load(before), json.load(after), args.project, args.provider)
    except OSError:
        parser.error("unable to read audit JSON")
    except ValueError as exc:
        parser.error(str(exc) if not isinstance(exc, json.JSONDecodeError) else "invalid audit JSON")
    print(json.dumps(result, ensure_ascii=False, separators=(",", ":"), allow_nan=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
