#!/usr/bin/env python3
"""Score preassigned Sol High/Medium task pairs from a local session audit."""
from __future__ import annotations

import argparse
from collections import Counter, defaultdict
from datetime import datetime
from fractions import Fraction
import json
from math import comb
from pathlib import Path
from statistics import median
from typing import Any


MIN_PAIRS = 20
TARGET = Fraction(15, 100)
MODEL = "gpt-6.2-sol"


def nonnegative(value: Any, name: str) -> int:
    if not isinstance(value, int) or isinstance(value, bool) or value < 0:
        raise ValueError(f"{name} must be a nonnegative integer")
    return value


def fresh_tokens(tokens: Any) -> int:
    if not isinstance(tokens, dict):
        raise ValueError("audit session is missing token totals")
    input_tokens = nonnegative(tokens.get("input"), "input tokens")
    cache_read = nonnegative(tokens.get("cached"), "cache-read tokens")
    if cache_read > input_tokens:
        raise ValueError("cache-read tokens exceed input tokens")
    return input_tokens - cache_read + nonnegative(tokens.get("output"), "output tokens")


def median_interval(samples: list[Fraction]) -> tuple[Fraction, Fraction] | None:
    """Conservative 95% order-statistic interval for the paired median."""
    ordered = sorted(samples)
    n = len(ordered)
    tail = 0
    rank = None
    for k in range(n // 2):
        tail += comb(n, k)
        if 40 * tail > 2**n:
            break
        rank = k
    return (ordered[rank], ordered[n - rank - 1]) if rank is not None else None


def as_time(value: Any) -> datetime | None:
    if not isinstance(value, str):
        return None
    try:
        value = datetime.fromisoformat(value.replace("Z", "+00:00"))
    except ValueError:
        return None
    return value if value.tzinfo is not None else None


def complete_span(row: dict[str, Any], window: tuple[datetime, datetime]) -> bool:
    span = row.get("observed_event_span")
    if not isinstance(span, dict):
        return False
    first, last = as_time(span.get("first")), as_time(span.get("last"))
    return first is not None and last is not None and window[0] <= first <= last < window[1]


def arm_result(arm: Any, by_session: dict[str, list[dict[str, Any]]], used_sessions: set[str],
               reviews_by_parent: Counter[str], window: tuple[datetime, datetime],
               effort: str) -> tuple[dict[str, Any], set[str]]:
    if not isinstance(arm, dict):
        raise ValueError("each arm must be an object")
    session_ids = arm.get("sessions")
    if not isinstance(session_ids, list) or not session_ids:
        raise ValueError("each task needs at least one Codex session")
    if type(arm.get("required_checks_passed")) is not bool:
        raise ValueError("required_checks_passed must be true or false")
    unresolved = nonnegative(arm.get("unresolved_p1_p2"), "unresolved_p1_p2")
    rework = nonnegative(arm.get("rework_count"), "rework_count")
    elapsed = arm.get("elapsed_seconds")
    if elapsed is not None:
        elapsed = nonnegative(elapsed, "elapsed_seconds")
    fresh = guardian = 0
    model_effort: Counter[str] = Counter()
    complete = True
    terminal = True
    expected_observed = False
    expected = f"{MODEL} / {effort}"
    for index, session_id in enumerate(session_ids):
        if not isinstance(session_id, str) or not session_id:
            raise ValueError("session IDs must be nonempty strings")
        if session_id in used_sessions:
            raise ValueError("a session was assigned more than once")
        used_sessions.add(session_id)
        recorded = [row for row in by_session.get(session_id, [])
                    if nonnegative(row.get("usage_records"), "usage_records") > 0]
        if not recorded:
            raise ValueError("an assigned session has no recorded Codex usage in the audit window")
        for row in recorded:
            breakdown = row.get("usage_breakdown") or {}
            if row.get("role") == "guardian" or "guardian" in breakdown.get("role", {}):
                raise ValueError("assign task sessions; linked automatic reviews are included by parent")
            fresh += fresh_tokens(row.get("tokens"))
            combinations = breakdown.get("model_effort", {})
            for name, usage in combinations.items():
                model_effort[name] += fresh_tokens(usage)
            if index == 0 and row.get("first_observed_usage_model_effort") == expected:
                expected_observed = True
            complete &= complete_span(row, window)
            terminal &= row.get("last_observed_task_event") in ("task_complete", "turn_aborted")
        guardian += reviews_by_parent[session_id]
    return {"fresh_tokens": fresh + guardian, "linked_guardian_fresh_tokens": guardian,
            "task_fresh_by_model_effort": dict(model_effort),
            "expected_model_effort": expected, "expected_observed_in_primary_session": expected_observed,
            "complete_observed_session_span": complete, "terminal_task_evidence": terminal,
            "required_checks_passed": arm["required_checks_passed"], "unresolved_p1_p2": unresolved,
            "rework_count": rework, "elapsed_seconds": elapsed}, set(session_ids)


def unlisted_subagents(session_ids: set[str], children: dict[str, set[str]]) -> set[str]:
    seen = set(session_ids)
    pending = list(session_ids)
    while pending:
        missing = children.get(pending.pop(), set()) - seen
        seen.update(missing)
        pending.extend(missing)
    return seen - session_ids


def compare(audit: Any, manifest: Any) -> dict[str, Any]:
    sessions = audit.get("sessions") if isinstance(audit, dict) else None
    pairs = manifest.get("pairs") if isinstance(manifest, dict) else None
    if not isinstance(sessions, list) or not isinstance(pairs, list):
        raise ValueError("expected audit.sessions and manifest.pairs arrays")
    window = audit.get("window")
    start = as_time(window.get("start")) if isinstance(window, dict) else None
    end = as_time(window.get("end_exclusive")) if isinstance(window, dict) else None
    if start is None or end is None or start >= end:
        raise ValueError("audit window must have ordered timezone-aware bounds")
    by_session: dict[str, list[dict[str, Any]]] = defaultdict(list)
    for row in sessions:
        if isinstance(row, dict) and row.get("provider") == "codex" and isinstance(row.get("session_id"), str):
            by_session[row["session_id"]].append(row)
    workflow = audit.get("workflow")
    if not isinstance(workflow, dict) or not isinstance(workflow.get("approval_reviews_by_parent"), list):
        raise ValueError("audit is missing parent-linked approval review data")
    gaps_by_session = workflow.get("codex_evidence_gaps_by_session")
    unattributed_gaps = workflow.get("codex_unattributed_evidence_gaps")
    incomplete_reviews = workflow.get("approval_reviews_incomplete_parent_sessions")
    links = workflow.get("codex_subagent_links")
    if (not isinstance(gaps_by_session, dict) or not isinstance(unattributed_gaps, dict)
            or not isinstance(incomplete_reviews, list) or not isinstance(links, list)):
        raise ValueError("audit is missing Codex session linkage or evidence-gap data; generate a new audit")
    if not all(isinstance(parent, str) and parent for parent in incomplete_reviews):
        raise ValueError("an incomplete approval review is missing a parent session ID")
    incomplete_sessions = {session for session, gaps in gaps_by_session.items() if gaps} | set(incomplete_reviews)
    children: dict[str, set[str]] = defaultdict(set)
    for link in links:
        parent = link.get("parent_session_id") if isinstance(link, dict) else None
        child = link.get("child_session_id") if isinstance(link, dict) else None
        if not isinstance(parent, str) or not parent or not isinstance(child, str) or not child:
            raise ValueError("subagent link must identify a parent and child session")
        children[parent].add(child)
    unlinked_reviews = nonnegative(workflow.get("approval_reviews_unlinked"), "approval_reviews_unlinked")
    reviews_by_parent: Counter[str] = Counter()
    for review in workflow["approval_reviews_by_parent"]:
        parent = review.get("parent_session_id") if isinstance(review, dict) else None
        if not isinstance(parent, str) or not parent:
            raise ValueError("approval review is missing a parent session ID")
        reviews_by_parent[parent] += fresh_tokens(review.get("review_tokens"))
    used_sessions: set[str] = set()
    pair_ids: set[str] = set()
    savings: list[Fraction] = []
    results = []
    quality_regressions = 0
    incomplete_pairs = 0
    complete_scan = not unattributed_gaps
    for pair in pairs:
        pair_id = pair.get("id") if isinstance(pair, dict) else None
        if not isinstance(pair_id, str) or not pair_id or pair_id in pair_ids:
            raise ValueError("pair IDs must be unique nonempty strings")
        pair_ids.add(pair_id)
        high, high_ids = arm_result(pair.get("high"), by_session, used_sessions, reviews_by_parent, (start, end), "high")
        medium, medium_ids = arm_result(pair.get("medium"), by_session, used_sessions, reviews_by_parent,
                                         (start, end), "medium")
        for arm, session_ids in ((high, high_ids), (medium, medium_ids)):
            arm["unlisted_linked_subagent_sessions"] = len(unlisted_subagents(session_ids, children))
            arm["sessions_with_audit_evidence_gaps"] = len(session_ids & incomplete_sessions)
            complete_scan &= not arm["sessions_with_audit_evidence_gaps"]
        if high["fresh_tokens"] <= 0:
            raise ValueError("a paired High baseline must have positive fresh token usage")
        saved = Fraction(high["fresh_tokens"] - medium["fresh_tokens"], high["fresh_tokens"])
        savings.append(saved)
        regressed = (not high["required_checks_passed"] or not medium["required_checks_passed"]
                     or high["unresolved_p1_p2"] > 0 or medium["unresolved_p1_p2"] > 0
                     or medium["rework_count"] > high["rework_count"])
        quality_regressions += int(regressed)
        missing_evidence = any(not arm["complete_observed_session_span"]
                               or not arm["terminal_task_evidence"]
                               or not arm["expected_observed_in_primary_session"]
                               or arm["unlisted_linked_subagent_sessions"]
                               or arm["sessions_with_audit_evidence_gaps"] for arm in (high, medium))
        incomplete_pairs += int(missing_evidence)
        results.append({"id": pair_id, "high": high, "medium": medium,
                        "fresh_token_saving": float(saved), "quality_regression": regressed,
                        "incomplete_evidence": missing_evidence})

    midpoint = median(savings) if savings else None
    bounds = median_interval(savings)
    if quality_regressions:
        decision = "hold_quality"
    elif incomplete_pairs or unlinked_reviews or not complete_scan:
        decision = "hold_evidence"
    elif len(results) < MIN_PAIRS:
        decision = "collect_more"
    elif midpoint is not None and midpoint >= TARGET and bounds is not None and bounds[0] > 0:
        decision = "ready_for_manual_review"
    else:
        decision = "hold_cost"
    return {"decision": decision, "matched_pairs": len(results), "minimum_pairs": MIN_PAIRS,
            "target_median_fresh_token_saving": float(TARGET),
            "median_fresh_token_saving": float(midpoint) if midpoint is not None else None,
            "median_saving_interval_95": [float(bound) for bound in bounds] if bounds is not None else None,
            "unlinked_review_turns_in_audit": unlinked_reviews,
            "complete_audit_scan": complete_scan,
            "quality_evidence": "manifest_attestation",
            "pairs_with_incomplete_evidence": incomplete_pairs,
            "pairs_with_quality_regression": quality_regressions, "pairs": results}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--audit", type=Path, required=True, help="local audit-agent-sessions.py JSON report")
    parser.add_argument("--pairs", type=Path, required=True, help="local preassigned task-pair manifest")
    args = parser.parse_args()
    try:
        with args.audit.open(encoding="utf-8") as audit, args.pairs.open(encoding="utf-8") as manifest:
            result = compare(json.load(audit), json.load(manifest))
    except (OSError, ValueError) as exc:
        parser.error(str(exc))
    print(json.dumps(result, indent=2, ensure_ascii=False, allow_nan=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
