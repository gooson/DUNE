"""Contract tests for the live AI evaluation result gate."""

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


SCRIPT = Path(__file__).resolve().parents[1] / "lib" / "verify-ai-evaluation-result.py"
REQUIRED = (
    "AIFeatureEvaluationTests/evaluatesHealthDataQA()",
    "AIFeatureEvaluationTests/evaluatesWorkoutTemplateGeneration()",
)


class VerifyAIEvaluationResultTests(unittest.TestCase):
    def run_report(self, content: bytes) -> subprocess.CompletedProcess[str]:
        with tempfile.TemporaryDirectory() as temporary:
            report = Path(temporary) / "result.json"
            report.write_bytes(content)
            return subprocess.run([sys.executable, str(SCRIPT), str(report)], capture_output=True, text=True)

    def run_gate(self, statuses: list[tuple[str, str]]) -> subprocess.CompletedProcess[str]:
        nodes = [
            {"nodeType": "Test Case", "nodeIdentifier": identifier, "result": result, "name": identifier}
            for identifier, result in statuses
        ]
        return self.run_report(json.dumps({"testNodes": [{"nodeType": "Test Suite", "children": nodes}]}).encode())

    def test_rejects_malformed_test_tree_with_a_location(self) -> None:
        passed = [
            {"nodeType": "Test Case", "nodeIdentifier": identifier, "result": "Passed"}
            for identifier in REQUIRED
        ]
        for payload, location in (
            ([], "root"),
            ({}, "testNodes"),
            ({"testNodes": {}}, "testNodes"),
            ({"testNodes": [*passed, None]}, "testNodes[2]"),
            ({"testNodes": [*passed, {"children": {}}]}, "testNodes[2].children"),
            ({"testNodes": [*passed, {"children": None}]}, "testNodes[2].children"),
            ({"testNodes": [{"children": [*passed, []]}]}, "testNodes[0].children[2]"),
        ):
            with self.subTest(location=location, payload=payload):
                completed = self.run_report(json.dumps(payload).encode())
                self.assertEqual(completed.returncode, 1)
                self.assertIn("Invalid AI evaluation result", completed.stderr)
                self.assertIn(location, completed.stderr)
                self.assertNotIn("Traceback", completed.stderr)
                self.assertEqual(completed.stdout, "")

    def test_reports_unreadable_result_without_a_traceback(self) -> None:
        for content in (b'{"testNodes":', bytes([255])):
            with self.subTest(content=content):
                completed = self.run_report(content)
                self.assertEqual(completed.returncode, 1)
                self.assertIn("Invalid AI evaluation result", completed.stderr)
                self.assertNotIn("Traceback", completed.stderr)

    def test_empty_test_nodes_are_missing_results(self) -> None:
        completed = self.run_report(b'{"testNodes":[]}')
        self.assertEqual(completed.returncode, 1)
        for identifier in REQUIRED:
            self.assertIn(f"{identifier}: missing", completed.stderr)

    def test_both_live_tests_pass(self) -> None:
        completed = self.run_gate([(identifier, "Passed") for identifier in REQUIRED])
        self.assertEqual(completed.returncode, 0)

    def test_skipped_model_test_is_incomplete(self) -> None:
        completed = self.run_gate([(REQUIRED[0], "Passed"), (REQUIRED[1], "Skipped")])
        self.assertEqual(completed.returncode, 1)
        self.assertIn("Skipped", completed.stderr)

    def test_missing_live_test_is_incomplete(self) -> None:
        completed = self.run_gate([(REQUIRED[0], "Passed")])
        self.assertEqual(completed.returncode, 1)
        self.assertIn("missing", completed.stderr)

    def test_conflicting_results_fail_in_both_orders(self) -> None:
        for nonpassing in ("Failed", "Skipped"):
            for statuses in (("Passed", nonpassing), (nonpassing, "Passed")):
                with self.subTest(statuses=statuses):
                    completed = self.run_gate([
                        (REQUIRED[0], statuses[0]),
                        (REQUIRED[1], "Passed"),
                        (REQUIRED[0], statuses[1]),
                    ])
                    self.assertEqual(completed.returncode, 1)
                    self.assertIn(REQUIRED[0], completed.stderr)
                    self.assertIn(nonpassing, completed.stderr)
                    self.assertIn("Passed", completed.stderr)

    def test_repeated_passes_allow_unrelated_failure(self) -> None:
        completed = self.run_gate([
            (REQUIRED[0], "Passed"),
            ("OtherTests/unrelated()", "Failed"),
            (REQUIRED[0], "Passed"),
            (REQUIRED[1], "Passed"),
        ])
        self.assertEqual(completed.returncode, 0)


if __name__ == "__main__":
    unittest.main()
