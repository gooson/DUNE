import importlib.util
from fractions import Fraction
from pathlib import Path
import unittest


SPEC = importlib.util.spec_from_file_location(
    "compare_session_efficiency", Path(__file__).resolve().parents[1] / "compare-session-efficiency.py")
pilot = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(pilot)
WINDOW = {"start": "2026-12-01T00:00:00Z", "end_exclusive": "2026-12-03T00:00:00Z"}
SPAN = {"first": "2026-12-02T00:00:00Z", "last": "2026-12-02T01:00:00Z"}


def usage(fresh, *, cached=50, output=10):
    output = min(output, fresh)
    return {"input": fresh - output + cached, "cached": cached, "output": output}


def fixture(size=20, medium_cost=80):
    sessions, pairs = [], []
    for index in range(size):
        pair = {"id": f"pair-{index}"}
        for effort, fresh in (("high", 100), ("medium", medium_cost)):
            name = f"{effort}-{index}"
            tokens = usage(fresh)
            selected = f"gpt-6.2-sol / {effort}"
            sessions.append({"provider": "codex", "session_id": name, "usage_records": 1, "tokens": tokens,
                             "observed_event_span": dict(SPAN), "last_observed_task_event": "task_complete",
                             "first_observed_usage_model_effort": selected,
                             "usage_breakdown": {"model_effort": {selected: tokens}}})
            pair[effort] = {"sessions": [name], "required_checks_passed": True,
                            "unresolved_p1_p2": 0, "rework_count": 0}
        pairs.append(pair)
    return {"sessions": sessions, "window": WINDOW, "coverage": {
        "read_errors": [], "malformed_lines": 0, "usage_events_without_timestamp": 0}, "workflow": {
        "approval_reviews_unlinked": 0, "approval_reviews_by_parent": []}}, {"pairs": pairs}


class SessionEfficiencyPilotTests(unittest.TestCase):
    def test_matched_pairs_use_fresh_usage_and_exact_median_interval(self):
        audit, manifest = fixture()
        outcome = pilot.compare(audit, manifest)
        self.assertEqual(outcome["decision"], "meets_pilot_criteria")
        self.assertEqual(outcome["median_fresh_token_saving"], 0.2)
        self.assertEqual(outcome["median_saving_interval_95"], [0.2, 0.2])
        self.assertEqual(outcome["pairs"][0]["medium"]["task_fresh_by_model_effort"], {"gpt-6.2-sol / medium": 80})
        self.assertEqual(pilot.median_interval([Fraction(n, 100) for n in range(20)]),
                         (Fraction(5, 100), Fraction(14, 100)))

    def test_reports_insufficient_and_inconclusive_cost_samples(self):
        self.assertEqual(pilot.compare(*fixture(5))["decision"], "collect_more")
        self.assertIsNone(pilot.compare(*fixture(5))["median_saving_interval_95"])
        self.assertEqual(pilot.compare(*fixture(medium_cost=90))["decision"], "hold_cost")
        audit, manifest = fixture()
        for row in audit["sessions"][1:13:2]:
            row["tokens"] = usage(110)
        self.assertEqual(pilot.compare(audit, manifest)["decision"], "hold_cost")

    def test_failed_checks_unresolved_findings_and_added_rework_prevent_expansion(self):
        for updates in ({"required_checks_passed": False}, {"unresolved_p1_p2": 1}, {"rework_count": 1}):
            with self.subTest(updates=updates):
                audit, manifest = fixture()
                manifest["pairs"][0]["medium"].update(updates)
                result = pilot.compare(audit, manifest)
                self.assertEqual(result["decision"], "hold_quality")
                self.assertEqual(result["pairs_with_quality_regression"], 1)

    def test_charges_rework_sessions_and_linked_approval_reviews_to_initial_arm(self):
        audit, manifest = fixture(1)
        audit["sessions"].append({"provider": "codex", "session_id": "fallback", "usage_records": 1,
                                  "tokens": usage(30), "observed_event_span": dict(SPAN),
                                  "last_observed_task_event": "turn_aborted"})
        audit["workflow"] = {"approval_reviews_unlinked": 4, "approval_reviews_by_parent": [
            {"parent_session_id": "medium-0", "review_tokens": usage(8)},
            {"parent_session_id": "fallback", "review_tokens": usage(12)},
            {"parent_session_id": "different-task", "review_tokens": usage(200)},
        ]}
        manifest["pairs"][0]["medium"]["sessions"].append("fallback")
        result = pilot.compare(audit, manifest)
        medium = result["pairs"][0]["medium"]
        self.assertEqual(medium["linked_guardian_fresh_tokens"], 20)
        self.assertEqual(medium["fresh_tokens"], 130)
        self.assertEqual(result["pairs"][0]["fresh_token_saving"], -0.3)
        self.assertEqual(result["unlinked_review_turns_in_audit"], 4)
        self.assertEqual(result["decision"], "hold_evidence")

    def test_a_provisional_saving_does_not_pass_with_incomplete_evidence(self):
        for problem in ("window", "effort", "review", "active_task", "scan"):
            with self.subTest(problem=problem):
                audit, manifest = fixture()
                medium = audit["sessions"][1]
                if problem == "window":
                    medium["observed_event_span"]["last"] = WINDOW["end_exclusive"]
                elif problem == "effort":
                    medium["first_observed_usage_model_effort"] = "gpt-6.2-sol / high"
                elif problem == "review":
                    audit["workflow"]["approval_reviews_unlinked"] = 1
                elif problem == "active_task":
                    medium["last_observed_task_event"] = "task_started"
                else:
                    audit["coverage"]["read_errors"] = [{"source": "unreadable.jsonl.zst"}]
                outcome = pilot.compare(audit, manifest)
                self.assertEqual(outcome["median_fresh_token_saving"], 0.2)
                self.assertEqual(outcome["decision"], "hold_evidence")

    def test_rejects_duplicate_missing_and_direct_guardian_sessions(self):
        audit, manifest = fixture(2)
        for sessions, message in ((["high-0"], "assigned more than once"), (["absent"], "no recorded")):
            with self.subTest(sessions=sessions):
                manifest["pairs"][0]["medium"]["sessions"] = sessions
                with self.assertRaisesRegex(ValueError, message):
                    pilot.compare(audit, manifest)
        manifest["pairs"][0]["medium"]["sessions"] = ["medium-0"]
        audit["sessions"][1]["role"] = "guardian"
        with self.assertRaisesRegex(ValueError, "linked automatic reviews"):
            pilot.compare(audit, manifest)

    def test_rejects_zero_reference_invalid_cache_and_non_boolean_quality(self):
        for changes, message in (
            ({"tokens": {"input": 0, "output": 0, "cached": 0}}, "positive fresh"),
            ({"tokens": {"input": 5, "output": 0, "cached": 6}}, "exceed input"),
        ):
            with self.subTest(changes=changes):
                audit, manifest = fixture(1)
                audit["sessions"][0].update(changes)
                with self.assertRaisesRegex(ValueError, message):
                    pilot.compare(audit, manifest)
        audit, manifest = fixture(1)
        manifest["pairs"][0]["medium"]["required_checks_passed"] = "true"
        with self.assertRaisesRegex(ValueError, "true or false"):
            pilot.compare(audit, manifest)

    def test_rejects_audit_with_missing_approval_coverage(self):
        audit, manifest = fixture(1)
        del audit["workflow"]
        with self.assertRaisesRegex(ValueError, "parent-linked approval review data"):
            pilot.compare(audit, manifest)


if __name__ == "__main__":
    unittest.main()
