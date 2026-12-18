import contextlib
import importlib.util
import io
import json
from pathlib import Path
import sys
import tempfile
import time
import unittest


ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location("ci_unit_tests", ROOT / "scripts/lib/ci-unit-tests.py")
CI = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(CI)


class CIUnitTests(unittest.TestCase):
    def test_budget_reserves_setup_and_diagnostics(self):
        self.assertEqual(CI.remaining_budget(100, 60, 480, 400), 2820)
        self.assertEqual(CI.remaining_budget(100, 30, 360, 2000), 0)
        with self.assertRaises(ValueError):
            CI.remaining_budget(101, 60, 480, 100)

    def run_fixture(self, source, budget=5):
        with tempfile.TemporaryDirectory() as directory:
            logs = Path(directory)
            started = time.time() - (60 - 10 - budget - 0.5)
            with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
                result = CI.run_unit_job("ios", started, 1, 10, logs,
                                         [sys.executable, "-u", "-c", source])
            return result, json.loads((logs / "unit-test-progress.json").read_text()), (
                logs / "unit-test-runner.log").read_text()

    def test_preserves_runner_exit_and_last_test(self):
        result, progress, log = self.run_fixture(
            "print('Compiling iOS unit tests before simulator boot; log: build.log')\n"
            "print('iOS test build succeeded.')\n"
            "print(\"Running iOS unit tests with scheme DUNETests\")\n"
            "print(\"Test Case 'Example/testOne' started.\")\n"
            "print(\"Test Case 'Example/testOne' passed (0.2 seconds).\")\n"
            "print('◇ Test anotherTest() started.')\n"
            "raise SystemExit(17)\n"
        )
        self.assertEqual(result, 17)
        self.assertEqual(progress["status"], "failed")
        self.assertEqual(progress["last_completed_test"]["name"], "Example/testOne")
        self.assertEqual(progress["last_started_test"]["name"], "anotherTest()")
        self.assertEqual(progress["phase"], "test")
        self.assertEqual(set(progress["phase_started_seconds"]), {"setup", "build", "simulator-readiness", "test"})
        self.assertIn("anotherTest()", log)

    def test_timeout_retains_partial_output(self):
        result, progress, log = self.run_fixture(
            "print('◇ Test waiting() started.')\nimport time\ntime.sleep(10)", budget=1)
        self.assertEqual(result, 124)
        self.assertEqual(progress["status"], "timeout")
        self.assertEqual(progress["last_started_test"]["name"], "waiting()")
        self.assertIsNone(progress["last_completed_test"])
        self.assertIn("waiting()", log)

    def test_success_preserves_status_without_inventing_test_results(self):
        result, progress, _ = self.run_fixture("print('runner finished')")
        self.assertEqual(result, 0)
        self.assertEqual(progress["status"], "success")
        self.assertIsNone(progress["last_completed_test"])

    def test_budget_exhaustion_does_not_start_runner(self):
        result, progress, log = self.run_fixture("raise SystemExit(99)", budget=-1)
        self.assertEqual(result, 124)
        self.assertEqual(progress["status"], "budget_exhausted")
        self.assertNotIn("99", log)

    def test_workflow_runs_budgeted_runner_then_uploads(self):
        source = (ROOT / ".github/workflows/test-unit.yml").read_text()
        self.assertIn("DUNE_CI_JOB_STARTED_EPOCH=$(date +%s)", source)
        self.assertIn("--reserve-seconds", source)
        self.assertIn("scripts/lib/ci-unit-tests.py", source)
        self.assertIn(".xcodebuild/unit-test*", source)
        self.assertIn("timeout-minutes: 4", source)


if __name__ == "__main__":
    unittest.main()
