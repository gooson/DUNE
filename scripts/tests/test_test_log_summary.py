"""Fixture tests for the bounded xcodebuild test summary."""

import errno
import importlib.util
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


HELPER = Path(__file__).resolve().parents[1] / "lib" / "test-log-summary.py"
SPEC = importlib.util.spec_from_file_location("test_log_summary", HELPER)
assert SPEC and SPEC.loader
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


class TestLogSummaryTests(unittest.TestCase):
    def summarize(self, contents: str, exit_status: int) -> tuple[str, Path]:
        with tempfile.TemporaryDirectory(prefix="test logs ") as directory:
            log_path = Path(directory) / "xcode build output.log"
            log_path.write_text(contents, encoding="utf-8")
            summary, _ = MODULE.summarize(log_path, exit_status, "UI tests")
            return summary, log_path

    def test_cli_reports_unreadable_log_on_stderr(self) -> None:
        with tempfile.TemporaryDirectory(prefix="test logs ") as directory:
            root = Path(directory)
            for path, status, error_number in (
                (root / "missing.log", 0, errno.ENOENT),
                (root, 65, errno.EISDIR),
            ):
                with self.subTest(path=path):
                    result = subprocess.run(
                        [sys.executable, str(HELPER), str(path), str(status),
                         "iOS unit tests", "--require-pass"],
                        capture_output=True, text=True,
                    )
                    self.assertEqual(result.returncode, 1)
                    self.assertEqual(result.stdout, "")
                    self.assertEqual(
                        result.stderr,
                        f"iOS unit tests: cannot read test log {str(path)!r}: "
                        f"{os.strerror(error_number)}\n",
                    )

    def test_failed_exit_overrides_success_line(self) -> None:
        summary, path = self.summarize(
            "Test Suite 'All tests' passed\nExecuted 42 tests, with 0 failures\n"
            "** TEST SUCCEEDED **\nerror: simulator disconnected\n",
            65,
        )
        self.assertIn("UI tests: failed (exit 65)", summary)
        self.assertIn("Last reported test count: 42", summary)
        self.assertIn("error: simulator disconnected", summary)
        self.assertIn(f"Full log: {path.resolve()}", summary)
        self.assertNotIn("UI tests: passed", summary)

    def test_unknown_count_when_no_execution_summary(self) -> None:
        summary, _ = self.summarize("Testing failed:\nerror: build failed\n", 1)
        self.assertIn("Last reported test count: unknown", summary)
        self.assertIn("error: build failed", summary)

    def test_long_log_is_bounded_and_keeps_recent_failures(self) -> None:
        lines = ["noise\n"] * 10_000
        lines += [f"error: failure {number} {'x' * 500}\n" for number in range(30)]
        summary, _ = self.summarize("".join(lines), 1)
        self.assertIn("Showing first and up to 11 recent distinct lines of 30 matching lines", summary)
        self.assertIn("failure 0", summary)
        self.assertIn("failure 29", summary)
        self.assertLess(len(summary), 5_000)

    def test_repeated_failure_lines_are_deduplicated(self) -> None:
        summary, _ = self.summarize("error: first\n" + "error: repeated\n" * 100, 1)
        self.assertEqual(summary.count("error: first"), 1)
        self.assertEqual(summary.count("error: repeated"), 1)

    def test_swift_testing_issue_keeps_source_location(self) -> None:
        summary, _ = self.summarize(
            '✘ Test "Workout streak" recorded an issue at StreakTests.swift:161:9: '
            "Expectation failed: count == 2\n"
            '✘ Test "Workout streak" failed after 0.015 seconds with 1 issue.\n'
            '✘ Suite "Streak" failed after 0.097 seconds with 1 issue.\n'
            "✘ Test run with 3 tests in 1 suite failed after 0.097 seconds with 1 issue.\n",
            65,
        )
        self.assertEqual(summary.count("StreakTests.swift:161:9"), 1)
        self.assertIn("Expectation failed: count == 2", summary)
        self.assertIn('Test "Workout streak" failed after', summary)
        self.assertIn('Suite "Streak" failed after', summary)
        self.assertIn("Last reported test count: 3", summary)

    def test_swift_testing_names_do_not_make_events_failures(self) -> None:
        summary, _ = self.summarize(
            '◇ Test "Retry after a failed attempt" started.\n'
            '2026-12-01T00:00:00Z ✔ Test "Report error: failed request" passed after 0.001 seconds.\n'
            '➜ Test "Handle failed sign-in" skipped.\n'
            '━ Test "Known failure" recorded a known issue at Known.swift:17:9: error: tolerated\n'
            "error: simulator disconnected\n",
            65,
        )
        self.assertIn("simulator disconnected", summary)
        self.assertNotIn("failed attempt", summary)
        self.assertNotIn("failed request", summary)
        self.assertNotIn("failed sign-in", summary)
        self.assertNotIn("Known.swift", summary)

    def test_sf_symbol_failure_keeps_source_location_in_cli_summary(self) -> None:
        issue = (
            "\U00100884  Test retry() recorded an issue at RetryTests.swift:42:5: "
            "Expectation failed: attempts == 2"
        )
        with tempfile.TemporaryDirectory() as directory:
            log = Path(directory) / "xcodebuild.log"
            log.write_text(
                f"2026-12-05T00:00:00Z {issue}\n"
                "\U00100884  Suite Retry failed after 0.001 seconds with 1 issue.\n"
                "\U00100884  Test run with 1 test in 1 suite failed after 0.001 seconds with 1 issue.\n",
                encoding="utf-8",
            )
            result = subprocess.run(
                [sys.executable, str(HELPER), str(log), "65", "iOS unit tests", "--require-pass"],
                capture_output=True, text=True, check=True,
            )

        self.assertIn("iOS unit tests: failed (exit 65)", result.stdout)
        self.assertIn("Last reported test count: 1", result.stdout)
        self.assertIn(f"  1: 2026-12-05T00:00:00Z {issue}", result.stdout)
        self.assertIn("Suite Retry failed after", result.stdout)

    def test_sf_symbol_nonfailures_do_not_hide_compiler_diagnostics(self) -> None:
        events = (
            ("\U001007C8", 'Test "Start error: marker" started.'),
            ("\U0010065F", 'Test "Skipped" skipped: "Details error: skip reason"'),
            ("\U0010105B", 'Test "Passed error: name" passed after 0.001 seconds.'),
            ("\U00100882", 'Test "Known" recorded a known issue at Known.swift:17:9: error: tolerated'),
            ("\U001001FF", 'Test "Warning" recorded a warning at Demo.swift:17:9: error: warning detail'),
        )
        summary, _ = self.summarize(
            "".join(f"{symbol}  {event}\n" for symbol, event in events)
            + "Demo.swift:5: error: compiler diagnostic\n",
            65,
        )
        for _, event in events:
            with self.subTest(event=event):
                self.assertNotIn(event, summary)
        self.assertIn("Demo.swift:5: error: compiler diagnostic", summary)

    def test_first_swift_testing_issue_survives_later_diagnostics(self) -> None:
        issue = (
            "✘ Test retry() recorded an issue with 1 argument count → 2 "
            "at RetryTests.swift:42:5: expected a retry"
        )
        diagnostics = [f"error: simulator diagnostic {number}" for number in range(30)]
        summary, _ = self.summarize(
            "\n".join(["error: first diagnostic", issue, *diagnostics, issue]) + "\n", 65,
        )
        failure_lines = [
            line for line in summary.splitlines()
            if line.startswith("  ") and line.split(":", 1)[0].strip().isdigit()
        ]
        self.assertEqual(len(failure_lines), 12)
        self.assertEqual(failure_lines[0], "  1: error: first diagnostic")
        self.assertEqual(failure_lines[1], f"  2: {issue}")
        self.assertEqual(failure_lines[-1], "  32: error: simulator diagnostic 29")

    def test_xctest_failure_with_result_suffix_is_reported(self) -> None:
        summary, _ = self.summarize(
            "UITests.swift:42: error: -[UITests testSave] : failed - missing button\n"
            "Test Case '-[UITests testSave]' failed (0.012 seconds).\n"
            "Executed 1 test, with 1 failure (0 unexpected) in 0.012 seconds\n",
            65,
        )
        self.assertIn("missing button", summary)
        self.assertIn("Test Case '-[UITests testSave]' failed", summary)
        self.assertIn("Last reported failures: 1", summary)

    def test_success_with_swift_testing_count(self) -> None:
        summary, _ = self.summarize("Test run with 5 tests passed after 1.2 seconds.\n", 0)
        self.assertIn("UI tests: passed", summary)
        self.assertIn("Last reported test count: 5", summary)
        self.assertNotIn("Failure details:", summary)

    def test_modern_swift_testing_count_overrides_xctest_zero(self) -> None:
        summary, _ = self.summarize(
            "Executed 0 tests, with 0 failures (0 unexpected)\n"
            "✔ Test run with 20 tests in 1 suite passed after 0.236 seconds.\n", 0)
        self.assertIn("Last reported test count: 20", summary)
        self.assertNotIn("Last reported failures: 0", summary)

    def test_modern_swift_testing_plural_suites(self) -> None:
        summary, _ = self.summarize("Test run with 21 tests in 2 suites passed after 1 second.\n", 0)
        self.assertIn("Last reported test count: 21", summary)

    def test_xctest_skipped_count_is_reported(self) -> None:
        summary, _ = self.summarize("Executed 3 tests, with 1 test skipped and 0 failures\n", 0)
        self.assertIn("Last reported test count: 3", summary)
        self.assertIn("Last reported skips: 1", summary)

    def test_mixed_framework_output_does_not_claim_total(self) -> None:
        summary, _ = self.summarize(
            "Executed 12 tests, with 0 failures (0 unexpected)\n"
            "Test run with 3 tests passed after 0.4 seconds.\n",
            0,
        )
        self.assertIn("Last reported test count: 3", summary)
        self.assertNotIn("Tests: 15", summary)

    def test_pass_gate_uses_swift_testing_symbols_in_both_console_formats(self) -> None:
        for skip, success in (("➜", "━"), ("\U0010065F", "\U00100882")):
            for total in (1, 2):
                with self.subTest(skip=skip, total=total), tempfile.TemporaryDirectory() as directory:
                    log_path = Path(directory) / "swift-testing.log"
                    log_path.write_text(
                        f"{skip} Test skippedFixture() skipped.\n"
                        f"{success}  Test run with {total} tests in 0 suites passed with 1 known issue.\n",
                        encoding="utf-8",
                    )
                    _, missing_pass = MODULE.summarize(log_path, 0, "Unit tests", require_pass=True)
                    self.assertEqual(missing_pass, total == 1)

    def test_swift_summary_reports_skips_and_cancellations(self) -> None:
        summary, _ = self.summarize(
            "➜ Suite DataFixtures skipped.\n"
            "➜ Test optionalFixture() skipped.\n"
            "\U0010065F Test interrupted() was cancelled after 0.001 seconds.\n"
            "diagnostic: ➜ Test simulated() skipped.\n"
            "✔ Test run with 3 tests in 1 suite passed after 0.236 seconds.\n",
            0,
        )
        self.assertIn("Last reported test count: 3", summary)
        self.assertIn("Last reported skips: 1", summary)
        self.assertIn("Last reported cancellations: 1", summary)

    def test_swift_outcome_is_read_after_the_quoted_display_name(self) -> None:
        cases = (
            (
                '➜ Test "Input "already" was cancelled after 1 second" (aka \'optionalFixture()\') '
                'skipped: "missing input"\n',
                "skips",
                "cancellations",
            ),
            (
                '➜ Test "Input "already" skipped: "absent"" (aka \'interrupted()\') '
                'was cancelled after 0.001 seconds with 1 known issue: "cancelled by marker"\n',
                "cancellations",
                "skips",
            ),
        )
        for event, expected, unexpected in cases:
            for name_format in ("verbose", "compact"):
                with self.subTest(expected=expected, name_format=name_format):
                    if name_format == "compact":
                        start, rest = event.split(" (aka '", 1)
                        record = start + rest.split("')", 1)[1]
                    else:
                        record = event
                    summary, _ = self.summarize(
                        record + "✔ Test run with 1 test passed after 0.001 seconds.\n", 0,
                    )
                    self.assertIn(f"Last reported {expected}: 1", summary)
                    self.assertNotIn(f"Last reported {unexpected}:", summary)

    def test_only_the_latest_summary_reports_incomplete_outcomes(self) -> None:
        first = (
            "➜ Test optionalFixture() skipped.\n"
            "➜ Test interrupted() was cancelled after 0.001 seconds.\n"
            "✔ Test run with 3 tests in 1 suite passed after 0.236 seconds.\n"
        )
        for latest in (
            "✔ Test run with 1 test passed after 0.1 seconds.\n",
            "Executed 1 test, with 0 failures\n",
        ):
            with self.subTest(latest=latest):
                summary, _ = self.summarize(first + latest, 0)
                self.assertIn("Last reported test count: 1", summary)
                self.assertNotIn("Last reported skips:", summary)
                self.assertNotIn("Last reported cancellations:", summary)

    def test_unquoted_skip_reason_can_contain_quotes(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            log_path = Path(directory) / "skipped.log"
            log_path.write_text(
                '➜ Test optionalFixture() skipped: requires "test data"\n'
                "✔ Test run with 1 test passed after 0.001 seconds.\n",
                encoding="utf-8",
            )
            summary, missing_pass = MODULE.summarize(log_path, 0, "Unit tests", require_pass=True)
            self.assertTrue(missing_pass)
            self.assertIn("Last reported skips: 1", summary)

    def test_new_swift_run_drops_counts_from_an_unfinished_run(self) -> None:
        for start in ("◇", "\U001007C8"):
            with self.subTest(start=start), tempfile.TemporaryDirectory() as directory:
                log_path = Path(directory) / "next-run.log"
                log_path.write_text(
                    f"{start} Test run started.\n"
                    "➜ Test optionalFixture() skipped.\n"
                    "➜ Test interrupted() was cancelled after 0.001 seconds.\n"
                    f"{start}  Test run started.\n"
                    "✔ Test liveFixture() passed after 0.001 seconds.\n"
                    "✔ Test run with 1 test in 1 suite passed after 0.001 seconds.\n",
                    encoding="utf-8",
                )
                summary, missing_pass = MODULE.summarize(log_path, 0, "Unit tests", require_pass=True)
                self.assertFalse(missing_pass)
                self.assertNotIn("Last reported skips:", summary)
                self.assertNotIn("Last reported cancellations:", summary)

    def test_all_cancelled_swift_tests_are_reported_without_pass_evidence(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            log_path = Path(directory) / "cancelled.log"
            log_path.write_text(
                "➜ Test interrupted() was cancelled after 0.001 seconds.\n"
                "✔ Test run with 1 test in 1 suite passed after 0.001 seconds.\n",
                encoding="utf-8",
            )
            summary, missing_pass = MODULE.summarize(log_path, 0, "Unit tests", require_pass=True)
            self.assertTrue(missing_pass)
            self.assertIn("Last reported cancellations: 1", summary)
            self.assertNotIn("Last reported skips:", summary)

    def test_default_cli_only_reports_the_supplied_exit_status(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            log_path = Path(directory) / "all-skipped.log"
            log_path.write_text("Executed 1 test, with 1 test skipped and 0 failures", encoding="utf-8")
            result = subprocess.run(
                [sys.executable, str(HELPER), str(log_path), "0", "UI tests"],
                capture_output=True, text=True, check=True,
            )
            self.assertIn("UI tests: passed", result.stdout)
            self.assertIn("Last reported skips: 1", result.stdout)

    def test_cli_accepts_log_path_with_spaces(self) -> None:
        with tempfile.TemporaryDirectory(prefix="test logs ") as directory:
            log_path = Path(directory) / "xcode build output.log"
            log_path.write_text("error: fixture failure\n", encoding="utf-8")
            result = subprocess.run(
                [sys.executable, str(HELPER), str(log_path), "65", "Watch UI tests"],
                capture_output=True,
                text=True,
                check=True,
            )
            self.assertIn("Watch UI tests: failed (exit 65)", result.stdout)
            self.assertIn(f"Full log: {log_path.resolve()}", result.stdout)


if __name__ == "__main__":
    unittest.main()
