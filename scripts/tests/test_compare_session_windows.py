import copy
import importlib.util
import json
from pathlib import Path
import unittest


SPEC = importlib.util.spec_from_file_location(
    "compare_session_windows", Path(__file__).resolve().parents[1] / "compare-session-windows.py")
comparison = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(comparison)

BEFORE = {"start": "2026-12-01T00:00:00Z", "end_exclusive": "2026-12-02T00:00:00Z"}
AFTER = {"start": "2026-12-03T09:00:00+09:00", "end_exclusive": "2026-12-04T09:00:00+09:00"}
MODEL = "gpt-6.2-sol / medium"


def usage(input_tokens=100, cached=70, output=10):
    return {"input": input_tokens, "cached": cached, "output": output, "total": input_tokens + output}


def session(session_id, role, project="DUNE", tokens=None, events=None, model=MODEL, provider="codex"):
    tokens = usage() if tokens is None else tokens
    has_usage = bool(tokens["total"])
    groups = {"project": {project: tokens}, "role": {role: tokens}, "model_effort": {model: tokens}}
    return {"session_id": session_id, "source": "/private/session-log.jsonl", "provider": provider,
            "project": project, "role": role, "usage_records": int(has_usage), "tokens": tokens,
            "events": events or {}, "usage_breakdown": groups if has_usage else {key: {} for key in groups}}


def audit(window, sessions=None):
    if sessions is None:
        sessions = [session("private-parent", "root", events={"task_complete": 2, "task_started": 3,
                                                              "turn_aborted": 1, "compacted": 1}),
                    session("private-child", "subagent"),
                    session("private-review", "guardian", events={"task_complete": 2}),
                    session("other-project", "root", project="Baliset"),
                    session("other-provider", "root", provider="claude"),
                    session("missing-usage", "root", tokens=usage(0, 0, 0))]
    linked = [{"project": "DUNE", "parent_session_id": "private-parent", "parent_turn_id": "private-turn",
               "review_turns": 1, "review_tokens": usage()}] if sessions else []
    known = sum(row["usage_records"] > 0 for row in sessions)
    return {"window": dict(window), "sessions": sessions, "coverage": {
        "files_discovered": 10, "files_scanned": 10, "read_errors": [], "malformed_lines": 0,
        "events_without_timestamp": 0, "usage_events_without_timestamp": 0, "usage_missing_response_id": 0,
        "usage_without_supported_fields": 0, "codex_foreign_usage_records": 0,
        "sessions_in_window": len(sessions), "sessions_with_known_usage": known,
        "sessions_without_known_usage": len(sessions) - known},
        "workflow": {"approval_reviews_by_parent": linked, "approval_reviews_unlinked": 3,
                     "approval_reviews_incomplete_parent_sessions": ["private-parent"],
                     "codex_evidence_gaps_by_session": {"private-parent": {"gap": 1}},
                     "codex_unattributed_evidence_gaps": {"unlinked": 1},
                     "waiting_by_project": {"DUNE": {"eligible_calls": 5, "matched_results": 4,
                                                      "unmatched_calls": 1, "running_results": 2,
                                                      "unknown_results": 1, "completed_results": 1,
                                                      "unclassified_process_wrapper_calls": 3,
                                                      "unchanged_running_results": 1}}}}


class SessionWindowTests(unittest.TestCase):
    def test_project_provider_roles_models_coverage_and_privacy(self):
        before, after = audit(BEFORE), audit(AFTER)
        result = comparison.compare(before, after)
        observed = result["before"]
        self.assertEqual(result["duration_seconds"], 86400)
        self.assertEqual(observed["tokens"]["fresh_tokens"], 120)
        self.assertEqual(observed["tokens"]["total"], 330)
        self.assertEqual(observed["tokens"]["cache_read_rate"], 0.7)
        self.assertEqual(observed["tokens"]["fresh_tokens_per_root_completed_turn"], 60)
        self.assertEqual(observed["roles"]["subagent"]["fresh_tokens"], 40)
        self.assertEqual(observed["root_and_subagent_fresh_tokens_per_root_completed_turn"], 40)
        self.assertEqual(observed["root_fresh_tokens_by_model_effort"], {MODEL: 40})
        self.assertEqual(observed["root_events"], {"task_started": 3, "task_complete": 2,
                                                   "turn_aborted": 1, "compacted": 1})
        self.assertEqual(observed["coverage"]["root_sessions_without_known_usage"], 1)
        workflow = observed["workflow"]
        self.assertEqual(workflow["guardian_reviews"]["parent_linked_review_turns"], 1)
        self.assertEqual(workflow["guardian_reviews"]["guardian_completed_turns"], 2)
        self.assertEqual(workflow["guardian_reviews"]["parent_linked_guardian_fresh_token_ratio"], 1)
        self.assertEqual(workflow["guardian_reviews"]["global_unlinked_review_turns"], 3)
        self.assertEqual(workflow["guardian_reviews"]["selected_incomplete_parent_sessions"], 1)
        self.assertEqual(workflow["selected_sessions_with_codex_evidence_gaps"], 1)
        self.assertEqual(workflow["wait"]["unchanged_running_results_per_root_completed_turn"], 0.5)
        self.assertEqual(workflow["wait"]["matched_result_rate"], 0.8)
        self.assertEqual(workflow["wait"]["unknown_results"], 1)
        self.assertEqual(workflow["wait"]["unclassified_process_wrapper_calls"], 3)
        self.assertIsNone(workflow["approval_requests"])
        serialized = json.dumps(result)
        for private in ("private-parent", "private-turn", "private-child", "/private/session-log"):
            self.assertNotIn(private, serialized)
        self.assertEqual(comparison.compare(before, after, provider="claude")["before"]["tokens"]["fresh_tokens"], 40)
        self.assertIsNone(comparison.compare(before, after, provider="claude")["before"]["workflow"])

    def test_changes_and_new_model_effort(self):
        before, after = audit(BEFORE), audit(AFTER)
        after["sessions"][0] = session("private-parent", "root", events={"task_complete": 1},
                                       tokens=usage(120, 60, 20), model="gpt-6.2-sol / high")
        result = comparison.compare(before, after)
        self.assertEqual(result["changes"]["tokens"]["fresh_tokens"]["delta"], 40)
        self.assertAlmostEqual(result["changes"]["tokens"]["fresh_tokens"]["relative_change"], 1 / 3)
        self.assertEqual(result["changes"]["root_events"]["task_complete"]["delta"], -1)
        models = result["changes"]["root_fresh_tokens_by_model_effort"]
        self.assertEqual(models[MODEL]["relative_change"], -1)
        self.assertIsNone(models["gpt-6.2-sol / high"]["relative_change"])
        self.assertEqual(result["after"]["root_fresh_tokens_by_model_effort"]["gpt-6.2-sol / high"], 80)

    def test_mixed_marginals_are_counted_once_without_guessing_joint_attribution(self):
        row = session("mixed", "root", tokens=usage(200, 140, 20), events={"task_complete": 1})
        row["usage_breakdown"]["project"]["DUNE"] = usage()
        row["usage_breakdown"]["project"]["Baliset"] = usage()
        row["usage_breakdown"]["role"]["root"] = usage()
        row["usage_breakdown"]["role"]["guardian"] = usage()
        before = audit(BEFORE, [row])
        result = comparison.compare(before, audit(AFTER, []))["before"]
        self.assertEqual(result["tokens"]["fresh_tokens"], 40)
        self.assertEqual(result["roles"]["unattributed"]["fresh_tokens"], 40)
        self.assertEqual(result["roles"]["guardian"]["fresh_tokens"], 0)
        self.assertEqual(result["coverage"]["ambiguous_project_role_usage_rows"], 1)
        self.assertEqual(result["coverage"]["excluded_ambiguous_event_rows"], 1)
        self.assertEqual(result["root_events"]["task_complete"], 0)
        self.assertIsNone(result["tokens"]["fresh_tokens_per_root_completed_turn"])
        # A constant model and role can be jointly attributed despite mixed projects.
        row["usage_breakdown"]["role"] = {"root": row["tokens"]}
        result = comparison.compare(before, audit(AFTER, []))["before"]
        self.assertEqual(result["roles"]["root"]["fresh_tokens"], 40)
        self.assertEqual(result["root_fresh_tokens_by_model_effort"], {MODEL: 40})
        row["usage_breakdown"]["model_effort"] = {MODEL: usage(), "gpt-6.2-sol / high": usage()}
        result = comparison.compare(before, audit(AFTER, []))["before"]
        self.assertEqual(result["coverage"]["root_fresh_tokens_without_joint_model_effort"], 40)
        self.assertEqual(result["root_fresh_tokens_by_model_effort"], {})

    def test_zero_usage_and_no_turns(self):
        result = comparison.compare(audit(BEFORE, []), audit(AFTER, []))
        self.assertEqual(result["before"]["tokens"]["fresh_tokens"], 0)
        self.assertIsNone(result["before"]["tokens"]["cache_read_rate"])
        self.assertIsNone(result["before"]["tokens"]["total_tokens_per_root_completed_turn"])
        self.assertIsNone(result["before"]["workflow"]["guardian_reviews"]["average_fresh_tokens_per_linked_review"])
        json.dumps(result, allow_nan=False)

    def test_optional_approval_request_metrics_and_coverage(self):
        before, after = audit(BEFORE), audit(AFTER)
        data = {"review_turns_observed": 3, "requests_observed": 3, "parsed_requests": 2,
                "unparsed_requests": 1, "repeat_candidate_requests": 1,
                "conflicting_parent_links": 1, "review_turns_with_incomplete_usage": 2,
                "parsed_review_fresh_tokens": 60, "review_fresh_tokens": 100,
                "categories": {"exec_git_remote_read": 1, "/untrusted/new-category": 1},
                "category_review_fresh_tokens": {"exec_git_remote_read": 40, "/untrusted/new-category": 20},
                "repeat_candidate_categories": {"exec_git_remote_read": 1}}
        before["workflow"]["approval_requests_by_project"] = {"DUNE": data}
        before["workflow"]["approval_request_coverage"] = data
        before["coverage"]["untimed_approval_request_messages"] = 2
        before["coverage"]["approval_request_messages_without_turn"] = 1
        before["coverage"]["read_errors"] = [{"file": "/raw/private-path", "error": "private token"}]
        result = comparison.compare(before, after)
        metrics = result["before"]["workflow"]["approval_requests"]
        self.assertEqual(metrics["repeat_candidates_per_root_completed_turn"], 0.5)
        self.assertEqual(metrics["categories"]["exec_git_remote_read"], 1)
        self.assertEqual(metrics["categories"]["unrecognized_category"], 1)
        self.assertEqual(metrics["repeat_candidate_categories"]["exec_git_remote_read"], 1)
        self.assertEqual(metrics["category_review_fresh_tokens"]["unrecognized_category"], 20)
        self.assertEqual(metrics["conflicting_parent_links"], 1)
        self.assertEqual(metrics["review_turns_with_incomplete_usage"], 2)
        self.assertEqual(result["before"]["coverage"]["untimed_approval_request_messages"], 2)
        self.assertEqual(result["before"]["coverage"]["approval_request_messages_without_turn"], 1)
        self.assertNotIn("/untrusted/new-category", json.dumps(result))
        self.assertEqual(result["before"]["workflow"]["global_approval_request_coverage"]["parsed_requests"], 2)
        self.assertIsNone(result["after"]["workflow"]["approval_requests"])
        self.assertFalse(result["before"]["coverage"]["scan_complete"])
        self.assertEqual(result["before"]["coverage"]["read_error_count"], 1)
        self.assertNotIn("/raw/private-path", json.dumps(result))

    def test_native_agent_approval_categories_remain_distinct(self):
        before, after = audit(BEFORE), audit(AFTER)
        before["workflow"]["approval_requests_by_project"] = {"DUNE": {
            "review_turns_observed": 4, "requests_observed": 4, "parsed_requests": 4,
            "review_fresh_tokens": 180, "parsed_review_fresh_tokens": 180,
            "repeat_candidate_requests": 1, "repeat_candidate_review_fresh_tokens": 30,
            "categories": {"native_agent_spawn": 2, "native_agent_followup": 1, "native_agent_message": 1},
            "category_review_fresh_tokens": {"native_agent_spawn": 100, "native_agent_followup": 50,
                                             "native_agent_message": 30},
            "repeat_candidate_categories": {"native_agent_spawn": 1}}}
        metrics = comparison.compare(before, after)["before"]["workflow"]["approval_requests"]
        self.assertEqual(metrics["categories"]["native_agent_spawn"], 2)
        self.assertEqual(metrics["categories"]["native_agent_followup"], 1)
        self.assertEqual(metrics["categories"]["native_agent_message"], 1)
        self.assertEqual(metrics["categories"]["unrecognized_category"], 0)
        self.assertEqual(metrics["category_review_fresh_tokens"]["native_agent_spawn"], 100)
        self.assertEqual(metrics["category_review_fresh_tokens"]["native_agent_followup"], 50)
        self.assertEqual(metrics["category_review_fresh_tokens"]["native_agent_message"], 30)
        self.assertEqual(metrics["repeat_candidate_categories"]["native_agent_spawn"], 1)

    def test_audit_version_and_exclusion_comparability(self):
        before, after = audit(BEFORE), audit(AFTER)
        result = comparison.compare(before, after)
        self.assertEqual(result["comparability"], {"audit_version_status": "unknown",
                                                   "exclusion_mode_status": "unknown",
                                                   "exclusion_selection_status": "unknown",
                                                   "exclusion_coverage_before": "unknown",
                                                   "exclusion_coverage_after": "unknown"})
        self.assertIsNone(result["before"]["audit_version"])
        self.assertIsNone(result["after"]["exclusions"])
        version = {"schema": 2, "implementation_sha256": "a" * 64}
        before["audit_version"] = version.copy()
        after["audit_version"] = version.copy()
        result = comparison.compare(before, after)
        self.assertEqual(result["comparability"]["audit_version_status"], "match")
        self.assertEqual(result["comparability"]["exclusion_mode_status"], "unknown")
        self.assertEqual(result["before"]["audit_version"], version)

        counts = {field: 0 for field in comparison.EXCLUSION_COUNT_FIELDS}
        before["exclusions"] = {**counts, "requested_codex_turn_ids": ["private-excluded-before-id"],
                                "guardian_codex_turn_ids": ["private-expanded-guardian-before-id"],
                                "excluded_events": 11, "excluded_modern_usage_records": 7}
        after["exclusions"] = {**counts, "requested_codex_turn_ids": ["private-excluded-after-id"],
                               "guardian_codex_turn_ids": [], "excluded_events": 4,
                               "excluded_legacy_usage_records": 3, "ambiguous_guardian_turns": 2}
        result = comparison.compare(before, after)
        statuses = result["comparability"]
        self.assertEqual(statuses["audit_version_status"], "match")
        self.assertEqual(statuses["exclusion_mode_status"], "match")
        self.assertEqual(statuses["exclusion_selection_status"], "mismatch")
        self.assertEqual(statuses["exclusion_coverage_before"], "no_reported_gaps")
        self.assertEqual(statuses["exclusion_coverage_after"], "incomplete")
        self.assertEqual(result["before"]["exclusions"]["requested_codex_turns"], 1)
        self.assertEqual(result["before"]["exclusions"]["expanded_guardian_codex_turns"], 1)
        self.assertEqual(result["before"]["exclusions"]["excluded_modern_usage_records"], 7)
        self.assertEqual(result["after"]["exclusions"]["excluded_legacy_usage_records"], 3)
        self.assertEqual(result["after"]["exclusions"]["ambiguous_guardian_turns"], 2)
        serialized = json.dumps(result)
        for private in ("private-excluded-before-id", "private-excluded-after-id", "private-expanded-guardian-before-id"):
            self.assertNotIn(private, serialized)

        after["audit_version"]["implementation_sha256"] = "b" * 64
        self.assertEqual(comparison.compare(before, after)["comparability"]["audit_version_status"], "mismatch")
        after["audit_version"] = {**version, "schema": 3}
        result = comparison.compare(before, after)
        self.assertEqual(result["comparability"]["audit_version_status"], "mismatch")
        self.assertEqual(result["comparability"]["exclusion_mode_status"], "unknown")
        self.assertEqual(result["comparability"]["exclusion_coverage_after"], "incomplete")
        after["audit_version"] = version.copy()
        after["exclusions"] = {**counts, "requested_codex_turn_ids": [], "guardian_codex_turn_ids": []}
        self.assertEqual(comparison.compare(before, after)["comparability"]["exclusion_mode_status"], "mismatch")
        before["exclusions"].pop("expansion_read_errors")
        self.assertEqual(comparison.compare(before, after)["comparability"]["exclusion_coverage_before"], "unknown")
        after.pop("audit_version")
        result = comparison.compare(before, after)
        self.assertEqual(result["comparability"]["audit_version_status"], "unknown")
        self.assertEqual(result["comparability"]["exclusion_mode_status"], "unknown")

    def test_unattributed_modern_usage_marks_exclusion_coverage_incomplete(self):
        before, after = audit(BEFORE), audit(AFTER)
        before["audit_version"] = {"schema": 2, "implementation_sha256": "a" * 64}
        before["exclusions"] = {**{field: 0 for field in comparison.EXCLUSION_COUNT_FIELDS},
                                "requested_codex_turn_ids": ["explicit-turn"], "guardian_codex_turn_ids": [],
                                "unattributed_modern_usage_records": 2}
        result = comparison.compare(before, after)
        self.assertEqual(result["before"]["exclusions"]["unattributed_modern_usage_records"], 2)
        self.assertEqual(result["comparability"]["exclusion_coverage_before"], "incomplete")

    def test_malformed_provenance_and_exclusion_metadata_rejected(self):
        before, after = audit(BEFORE), audit(AFTER)
        before["audit_version"] = {"schema": 2, "implementation_sha256": "/private/invalid-hash"}
        with self.assertRaises(ValueError):
            comparison.compare(before, after)
        before["audit_version"]["implementation_sha256"] = "a" * 64
        before["exclusions"] = {"requested_codex_turn_ids": ["duplicate", "duplicate"],
                                "guardian_codex_turn_ids": []}
        with self.assertRaises(ValueError):
            comparison.compare(before, after)
        before["exclusions"]["requested_codex_turn_ids"] = ["valid"]
        before["exclusions"]["excluded_events"] = -1
        with self.assertRaises(ValueError):
            comparison.compare(before, after)

    def test_disordered_overlapping_unequal_naive_and_empty_windows_are_rejected(self):
        for after in (BEFORE, {"start": "2026-12-02T00:00:00Z", "end_exclusive": "2026-12-04T00:00:00Z"},
                      {"start": "2026-12-03T00:00:00", "end_exclusive": "2026-12-04T00:00:00"},
                      {"start": "2026-12-03T00:00:00Z", "end_exclusive": "2026-12-03T00:00:00Z"}):
            with self.subTest(after=after), self.assertRaises(ValueError):
                comparison.compare(audit(BEFORE), audit(after))
        with self.assertRaises(ValueError):
            comparison.compare(audit(AFTER), audit(BEFORE))

    def test_inconsistent_counts_and_negative_or_unsupported_numbers_are_rejected(self):
        baseline = audit(BEFORE)
        for invalid in (-1, float("nan"), True, 1.2):
            before = copy.deepcopy(baseline)
            before["sessions"][0]["tokens"]["cached"] = invalid
            with self.subTest(invalid=invalid), self.assertRaises(ValueError):
                comparison.compare(before, audit(AFTER))
        for path, value in (("sessions_in_window", 2), ("files_scanned", 11)):
            before = copy.deepcopy(baseline)
            before["coverage"][path] = value
            with self.subTest(path=path), self.assertRaises(ValueError):
                comparison.compare(before, audit(AFTER))
        before = copy.deepcopy(baseline)
        before["sessions"][0]["usage_breakdown"]["project"] = {"DUNE": usage(1, 0, 1)}
        with self.assertRaises(ValueError):
            comparison.compare(before, audit(AFTER))
        before = copy.deepcopy(baseline)
        before["workflow"]["waiting_by_project"]["DUNE"]["matched_results"] = 6
        with self.assertRaises(ValueError):
            comparison.compare(before, audit(AFTER))


if __name__ == "__main__":
    unittest.main()
