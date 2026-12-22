"""Contract tests for the iOS UI runner's argv and execution evidence."""

from __future__ import annotations

import shlex
import shutil
import hashlib
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
RUNNER = ROOT / "scripts/test-ui.sh"
WATCH_RUNNER = ROOT / "scripts/test-watch-ui.sh"
UNIT_RUNNER = ROOT / "scripts/test-unit.sh"
VERIFIER = ROOT / "scripts/lib/verify-ui-test-log.py"
SMOKE = "DUNEUITests/DashboardSmokeTests"
EXTRA = "DUNEUITests/TodaySettingsRegressionTests"
DEFAULT_SKIP = "DUNEUITests/ActivitySmokeTests/testPullToRefreshShowsWaveIndicator"
DUO_UDID = "5A2A5D3F-3D53-4326-99DE-47823CA256FA"


def dry_run(*args: str) -> tuple[subprocess.CompletedProcess[str], list[str]]:
    result = subprocess.run(["bash", str(RUNNER), "--dry-run", *args], cwd=ROOT,
                            text=True, capture_output=True)
    command = next((line.removeprefix("DRY_RUN_COMMAND=") for line in result.stdout.splitlines()
                    if line.startswith("DRY_RUN_COMMAND=")), "")
    return result, shlex.split(command)


def values(command: list[str], flag: str) -> list[str]:
    return [command[i + 1] for i, part in enumerate(command[:-1]) if part == flag]


def dry_verify_command(result: subprocess.CompletedProcess[str]) -> list[str]:
    command = next((line.removeprefix("DRY_RUN_VERIFY_COMMAND=")
                    for line in result.stdout.splitlines()
                    if line.startswith("DRY_RUN_VERIFY_COMMAND=")), "")
    return shlex.split(command)


def fake_runner_tools(directory: Path) -> Path:
    """Keep fixture runs independent of live simulator state and XcodeGen."""
    fake_bin = directory / "bin"
    fake_bin.mkdir()
    python = fake_bin / "python3"
    python.write_text("#!/bin/sh\ncase \"$1:$3\" in "
                      "*/simulator-test-lock.py:--verify) exit 0 ;; esac\n"
                      'case "$1:$2" in\n'
                      '*/worktree-simulator-registry.py:is-orphan) exit 1 ;;\n'
                      '*/worktree-simulator-registry.py:cleanup-name) '
                      'printf "reset\\n" >> "$FAKE_ACTIONS"; touch "$FAKE_RESET_DONE"; exit 0 ;;\n'
                      '*/worktree-simulator-registry.py:is-recorded|*/worktree-simulator-registry.py:verify-owned) '
                      'if [ "$FAKE_UNOWNED_SIMULATOR" = 1 ]; then exit 1; fi; exit 0 ;;\n'
                      '*/worktree-simulator-registry.py:record) exit 0 ;;\nesac\n'
                      f'exec "{sys.executable}" "$@"\n')
    python.chmod(0o755)
    xcodegen = fake_bin / "xcodegen"
    xcodegen.write_text("#!/bin/sh\necho 'Unexpected XcodeGen invocation in runner fixture' >&2\nexit 1\n")
    xcodegen.chmod(0o755)
    return fake_bin


class RunnerOptionValueTests(unittest.TestCase):
    def intercepted_run(self, runner: Path, *args: str, **overrides: str):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            invocations = root / "invocations.jsonl"
            shim = root / "capture"
            shim.write_text(f"#!{sys.executable}\n"
                            "import json, os, sys\n"
                            "with open(os.environ['DUNE_TEST_INVOCATIONS'], 'a') as output:\n"
                            "    output.write(json.dumps(sys.argv) + '\\n')\n")
            shim.chmod(0o755)
            for tool in ("python3", "xcrun", "xcodebuild", "xcodegen"):
                (root / tool).symlink_to(shim)
            env = {**os.environ, "PATH": str(root) + os.pathsep + os.environ["PATH"],
                   "DUNE_TEST_INVOCATIONS": str(invocations),
                   "DUNE_UI_WATCHDOG_ACTIVE": "", "DUNE_SIM_TEST_LOCK_FD": "",
                   "DUNE_UI_TEST_WALL_TIMEOUT": "", **overrides}
            result = subprocess.run(["/bin/bash", str(runner), *args], cwd=ROOT,
                                    env=env, text=True, capture_output=True, timeout=10)
            commands = [json.loads(line)[1:] for line in invocations.read_text().splitlines()] \
                if invocations.exists() else []
            return result, commands

    def test_bad_value_options_stop_before_external_commands(self) -> None:
        shared = ("--log-file", "--skip-testing", "--only-testing", "--test-plan")
        for runner, options in ((RUNNER, (*shared, "--simulator-udid")), (WATCH_RUNNER, shared)):
            for option in options:
                for value in ((), ("",), ("-",), ("--smoke",)):
                    with self.subTest(runner=runner.name, option=option, value=value):
                        result, commands = self.intercepted_run(runner, option, *value)
                        self.assertEqual((result.returncode, commands), (2, []), result.stderr)
                        self.assertIn(f"{option} requires", result.stderr)

    def test_malformed_ios_uuid_stops_before_watchdog(self) -> None:
        result, commands = self.intercepted_run(RUNNER, "--simulator-udid", "not-a-uuid")
        self.assertEqual((result.returncode, commands), (2, []))
        self.assertIn("Invalid simulator UDID", result.stderr)

    def test_watch_rejects_bad_values_after_cleanup_request(self) -> None:
        result, commands = self.intercepted_run(WATCH_RUNNER, "--cleanup-simulators", "--log-file")
        self.assertEqual((result.returncode, commands), (2, []))
        self.assertIn("--log-file requires", result.stderr)

    def test_dedicated_vision_runner_wraps_no_options_in_deadline_and_lock(self) -> None:
        runner = ROOT / "scripts/vision-window-placement-smoke.sh"
        result, commands = self.intercepted_run(runner, DUNE_REQUIRE_OWNED_SIMULATOR="1")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(Path(commands[0][0]).name, "command-deadline.py")
        self.assertEqual(values(commands[0], "--seconds"), ["1200"])
        self.assertEqual(commands[0][-1], str(runner))
        result, commands = self.intercepted_run(runner, DUNE_REQUIRE_OWNED_SIMULATOR="1",
                                                DUNE_UI_WATCHDOG_ACTIVE="1")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(Path(commands[0][0]).name, "simulator-test-lock.py")
        self.assertEqual(commands[0][-1], str(runner))

    def test_normal_watch_watchdog_uses_log_and_preserves_options(self) -> None:
        log_args = ("--log-file", "first.log", "--log-file", "./-test results/watch.log")
        cases = (
            ((), {}, "10800", ".xcodebuild/watch-ui-test.log"),
            (("--smoke", *log_args), {}, "1800", log_args[-1]),
            (("--only-testing", "DUNEWatchUITests/WatchHomeSmokeTests"),
             {}, "1800", ".xcodebuild/watch-ui-test.log"),
            (("--only-testing", "DUNEWatchUITests/WatchHomeSmokeTests", *log_args),
             {"DUNE_UI_TEST_WALL_TIMEOUT": "1200"}, "1200", log_args[-1]),
        )
        for args, env, timeout, log in cases:
            with self.subTest(args=args):
                result, commands = self.intercepted_run(WATCH_RUNNER, *args, **env)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(len(commands), 1)
                command = commands[0]
                self.assertEqual(Path(command[0]).name, "command-deadline.py")
                self.assertEqual(values(command, "--seconds"), [timeout])
                self.assertEqual(values(command, "--activity-file"), [log])
                self.assertEqual(command[command.index("--") + 1:], [str(WATCH_RUNNER), *args])

    def test_ios_dry_run_preserves_explicit_log_path(self) -> None:
        log = "./-test results/ios.log"
        result, command = dry_run("--log-file", log, "--test-plan", "DUNEUITests-PR",
                                  "--only-testing", SMOKE)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(values(command, "-testPlan"), ["DUNEUITests-PR"])
        self.assertEqual(values(command, "-only-testing"), [SMOKE])
        self.assertEqual(values(dry_verify_command(result), "--log"), [log])

    def test_watch_lock_preserves_original_options(self) -> None:
        args = ("--no-regen", "--test-plan", "DUNEWatchUITests-PR",
                "--log-file", "./-test results/watch.log")
        result, commands = self.intercepted_run(WATCH_RUNNER, *args, DUNE_UI_WATCHDOG_ACTIVE="1")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(len(commands), 1)
        self.assertEqual(Path(commands[0][0]).name, "simulator-test-lock.py")
        self.assertEqual(commands[0][1:], [str(ROOT), "--", str(WATCH_RUNNER), *args])


class RunnerArgvTests(unittest.TestCase):
    def test_explicit_simulator_dry_run_uses_exact_id_without_simulator_calls(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            fake_bin = Path(directory)
            marker = fake_bin / "xcrun-called"
            fake = fake_bin / "xcrun"
            fake.write_text(f"#!/bin/sh\ntouch '{marker}'\nexit 1\n")
            fake.chmod(0o755)
            result = subprocess.run(["bash", str(RUNNER), "--dry-run", "--simulator-udid", DUO_UDID],
                                    cwd=ROOT, env={**os.environ, "PATH": str(fake_bin) + os.pathsep + os.environ["PATH"]},
                                    text=True, capture_output=True)
            command = next((line.removeprefix("DRY_RUN_COMMAND=")
                            for line in result.stdout.splitlines() if line.startswith("DRY_RUN_COMMAND=")), "")
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(values(shlex.split(command), "-destination"), ["id=" + DUO_UDID])
            self.assertFalse(marker.exists(), "Dry-run must not query, boot, or clone a simulator")

    def test_invalid_explicit_simulator_udid_fails_without_command(self) -> None:
        for value in ("", "not-a-uuid", DUO_UDID + "-extra"):
            with self.subTest(value=value):
                result, command = dry_run("--simulator-udid", value)
                self.assertEqual(result.returncode, 2)
                self.assertEqual(command, [])

    def test_dry_run_does_not_verify_or_wait_for_simulator_lock(self) -> None:
        result = subprocess.run(["bash", str(RUNNER), "--dry-run"], cwd=ROOT,
                                env={**os.environ, "DUNE_SIM_TEST_LOCK_FD": "invalid"},
                                text=True, capture_output=True, timeout=10)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertNotIn("simulator test lock", result.stderr)

    def test_dry_run_cannot_cleanup_in_either_option_order(self) -> None:
        for args in [("--dry-run", "--cleanup-simulators"),
                     ("--cleanup-simulators", "--dry-run")]:
            with self.subTest(args=args):
                result = subprocess.run(["bash", str(RUNNER), *args], cwd=ROOT,
                                        text=True, capture_output=True)
                self.assertEqual(result.returncode, 2)
                self.assertIn("cannot be combined", result.stderr)

    def test_default_is_full_target(self) -> None:
        result, command = dry_run()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(values(command, "-testPlan"), ["DUNEUITests-Full"])
        self.assertEqual(values(command, "-only-testing"), ["DUNEUITests"])

    def test_plain_smoke_keeps_suite_and_exclusions(self) -> None:
        result, command = dry_run("--smoke")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(values(command, "-testPlan"), ["DUNEUITests-PR"])
        self.assertIn(SMOKE, values(command, "-only-testing"))
        self.assertIn(DEFAULT_SKIP, values(command, "-skip-testing"))
        verify = dry_verify_command(result)
        self.assertEqual(values(verify, "--only"), values(command, "-only-testing"))
        self.assertEqual(values(verify, "--skip"), values(command, "-skip-testing"))

    def test_smoke_and_explicit_union_uses_full_plan(self) -> None:
        result, command = dry_run("--smoke", "--only-testing", EXTRA)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(values(command, "-testPlan"), ["DUNEUITests-Full"])
        self.assertIn(SMOKE, values(command, "-only-testing"))
        self.assertIn(EXTRA, values(command, "-only-testing"))
        verify = dry_verify_command(result)
        self.assertEqual(values(verify, "--only"), values(command, "-only-testing"))
        self.assertEqual(values(verify, "--skip"), values(command, "-skip-testing"))

    def test_explicit_suite_overrides_smoke_default_skip(self) -> None:
        result, command = dry_run("--smoke", "--only-testing", "DUNEUITests/ActivitySmokeTests")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertNotIn(DEFAULT_SKIP, values(command, "-skip-testing"))

    def test_user_skip_still_wins(self) -> None:
        result, command = dry_run("--smoke", "--only-testing", "DUNEUITests/ActivitySmokeTests",
                                  "--skip-testing", DEFAULT_SKIP)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn(DEFAULT_SKIP, values(command, "-skip-testing"))

    def test_log_path_with_spaces_is_preserved_and_no_log_created(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "UI results" / "test log.txt"
            result, command = dry_run("--log-file", str(path))
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(values(command, "-destination"), ["platform=iOS Simulator,name=iPhone 17,OS=27.0"])
            self.assertFalse(path.parent.exists())

    def test_invalid_selector_and_excluded_plan_fail(self) -> None:
        for args in [("--only-testing", "DUNEUITests/Full/TodaySettingsRegressionTests"),
                     ("--only-testing", "DUNEUITests/UITestBaseCase"),
                     ("--only-testing", "DUNEUITests/HealthKitPermissionUITests"),
                     ("--test-plan", "DUNEUITests-PR", "--only-testing", "DUNEUITests/SakuraThemeSnapshotTests")]:
            with self.subTest(args=args):
                result, command = dry_run(*args)
                self.assertNotEqual(result.returncode, 0)
                self.assertEqual(command, [])

    def test_ios_method_must_be_a_test_in_its_suite(self) -> None:
        for method in ("setUpWithError", "testSeededToolbarBodyRecordOpensForm"):
            selector = "DUNEUITests/WellnessSmokeTests/" + method
            with self.subTest(selector=selector):
                result, command = dry_run("--only-testing", selector)
                self.assertEqual(result.returncode, 1, result.stdout)
                self.assertIn("unknown UI test method: " + selector, result.stderr)
                self.assertEqual(command, [])
        selector = "DUNEUITests/WellnessSeededSmokeTests/testSeededToolbarBodyRecordOpensForm"
        result, command = dry_run("--only-testing", selector)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(values(command, "-only-testing"), [selector])


class LogVerifierTests(unittest.TestCase):
    def verify(self, contents: str, *args: str) -> subprocess.CompletedProcess[str]:
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "log with spaces.txt"
            path.write_text(contents)
            return subprocess.run([sys.executable, str(VERIFIER), "--log", str(path), *args],
                                  text=True, capture_output=True)

    def test_plan_rejects_malformed_target_structure(self) -> None:
        fixtures = (
            ([], "root"),
            ({"testTargets": None}, "testTargets"),
            ({"testTargets": [None]}, "testTargets[0]"),
            ({"testTargets": [{"target": None}]}, "testTargets[0].target"),
            ({"testTargets": [{"target": {"name": 3}}]}, "testTargets[0].target.name"),
        )
        with tempfile.TemporaryDirectory() as directory:
            plan = Path(directory) / "Malformed.xctestplan"
            for document, field in fixtures:
                with self.subTest(document=document):
                    plan.write_text(json.dumps(document))
                    result = subprocess.run([sys.executable, str(VERIFIER), "--check-plan", str(plan)],
                                            text=True, capture_output=True)
                    self.assertEqual(result.returncode, 1, result.stderr)
                    self.assertIn(f"invalid test plan {plan}, field {field}", result.stderr)
                    self.assertNotIn("Traceback", result.stderr)

    def test_plan_rejects_malformed_filters_before_selecting_tests(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            plan = root / "Malformed.xctestplan"
            (root / "Fixture.swift").write_text(
                "final class FixtureTests: XCTestCase {\n"
                "    func testOpen() {}\n"
                "}\n"
            )
            for target in ("DUNEUITests", "DUNEWatchUITests"):
                for key, value in (("skippedTests", "FixtureTests"), ("selectedTests", None),
                                   ("selectedTests", ["FixtureTests", 3]), ("skippedTests", ["  "])):
                    with self.subTest(target=target, key=key, value=value):
                        entry = {"target": {"name": target}, key: value}
                        plan.write_text(json.dumps({"testTargets": [entry]}))
                        result = subprocess.run(
                            [sys.executable, str(VERIFIER), "--check-plan", str(plan),
                             "--target", target, "--only", f"{target}/FixtureTests/testOpen"],
                            text=True, capture_output=True,
                        )
                        self.assertEqual(result.returncode, 1, result.stderr)
                        self.assertIn(f"invalid test plan {plan}, field testTargets[0].{key}", result.stderr)
                        self.assertNotIn("Traceback", result.stderr)

    def test_unrestricted_target_does_not_hide_invalid_matching_filters(self) -> None:
        target = {"name": "DUNEUITests"}
        with tempfile.TemporaryDirectory() as directory:
            plan = Path(directory) / "Malformed.xctestplan"
            plan.write_text(json.dumps({"testTargets": [
                {"target": target},
                {"target": target, "skippedTests": {"FixtureTests": True}},
            ]}))
            result = subprocess.run([sys.executable, str(VERIFIER), "--check-plan", str(plan)],
                                    text=True, capture_output=True)
            self.assertEqual(result.returncode, 1, result.stderr)
            self.assertIn("testTargets[1].skippedTests must be an array", result.stderr)

    def test_whole_target_plan_requires_eligible_tests(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            plan = root / "Fixture.xctestplan"
            (root / "Fixture.swift").write_text(
                "final class FixtureTests: XCTestCase {\n"
                "    func testOpen() {}\n"
                "    func testClose() {}\n"
                "}\n"
            )
            for target, other in (("DUNEUITests", "DUNEWatchUITests"),
                                  ("DUNEWatchUITests", "DUNEUITests")):
                command = [sys.executable, str(VERIFIER), "--check-plan", str(plan), "--target", target]
                for requested in ([], ["--only", target]):
                    cases = [
                        ([], "does not contain target"),
                        ([{}], None),
                        ([{"selectedTests": []}], "excludes requested selector"),
                        ([{"selectedTests": ["MissingTests"]}], "excludes requested selector"),
                        ([{"selectedTests": ["FixtureTests/testOpen()"],
                           "skippedTests": ["FixtureTests/testOpen"]}], "excludes requested selector"),
                        ([{"skippedTests": ["FixtureTests"]}], "excludes requested selector"),
                        ([{"skippedTests": ["FixtureTests/testOpen"]}], None),
                        ([{"selectedTests": ["FixtureTests/testOpen"], "skippedTests": ["FixtureTests"]},
                          {"selectedTests": ["FixtureTests/testClose()"]}], None),
                        ([{"selectedTests": ["FixtureTests/testOpen"], "skippedTests": ["FixtureTests/testOpen"]},
                          {"selectedTests": ["FixtureTests/testClose"], "skippedTests": ["FixtureTests/testClose"]}],
                         "excludes requested selector"),
                    ]
                    for filters, error in cases:
                        with self.subTest(target=target, requested=requested, filters=filters):
                            entries = [{"target": {"name": other}}]
                            entries.extend({"target": {"name": target}, **entry} for entry in filters)
                            plan.write_text(json.dumps({"testTargets": entries}))
                            run = subprocess.run(command + requested, text=True, capture_output=True)
                            self.assertEqual(run.returncode, int(error is not None), run.stderr)
                            if error:
                                self.assertIn(error, run.stderr)
                                self.assertIn(target, run.stderr)

    def test_plan_validation_requires_xctest_method_signature(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            plan = root / "Fixture.xctestplan"
            plan.write_text(json.dumps({"testTargets": [{"target": {"name": "DUNEUITests"}}]}))
            (root / "Fixture.swift").write_text(
                "final class FixtureTests: XCTestCase {\n"
                "    func testExample() async throws -> Void {}\n"
                "    func testWithArgument(_ value: Int) {}\n"
                "    func testWithReturn() -> Int { 1 }\n"
                "    static func testStatic() {}\n"
                "}\n"
            )
            command = [sys.executable, str(VERIFIER), "--check-plan", str(plan)]
            for method, status in (("testExample", 0), ("testWithArgument", 1),
                                   ("testWithReturn", 1), ("testStatic", 1)):
                with self.subTest(method=method):
                    selector = "DUNEUITests/FixtureTests/" + method
                    result = subprocess.run(command + ["--only", selector], text=True, capture_output=True)
                    self.assertEqual(result.returncode, status, result.stderr)
                    if status:
                        self.assertIn("unknown UI test method: " + selector, result.stderr)

    def test_plan_checks_whether_the_requested_suite_has_any_eligible_methods(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            plan = root / "Fixture.xctestplan"
            (root / "Fixture.swift").write_text(
                "final class FixtureTests: XCTestCase {\n"
                "    func testOpen() {}\n"
                "    func testClose() {}\n"
                "}\n"
            )
            for target, other_target in (("DUNEUITests", "DUNEWatchUITests"),
                                         ("DUNEWatchUITests", "DUNEUITests")):
                for skipped, other_skipped, suffix, status in (
                    (["FixtureTests"], [], "/FixtureTests", 1),
                    (["FixtureTests/testOpen", "FixtureTests/testClose"], [], "/FixtureTests", 1),
                    (["FixtureTests/testOpen"], [], "/FixtureTests", 0),
                    (["FixtureTests/testOpen"], [], "/FixtureTests/testOpen", 1),
                    (["FixtureTests/testOpen"], [], "/FixtureTests/testClose", 0),
                    ([], ["FixtureTests"], "/FixtureTests", 0),
                    ([], ["FixtureTests"], "/FixtureTests/testOpen", 0),
                    (["FixtureTests"], [], "", 1),
                ):
                    with self.subTest(target=target, skipped=skipped, other_skipped=other_skipped,
                                      suffix=suffix):
                        plan.write_text(json.dumps({"testTargets": [
                            {"target": {"name": other_target}, "skippedTests": other_skipped},
                            {"target": {"name": target}, "skippedTests": skipped},
                        ]}))
                        selector = target + suffix
                        command = [sys.executable, str(VERIFIER), "--check-plan", str(plan),
                                   "--target", target, "--only", selector]
                        result = subprocess.run(command, text=True, capture_output=True)
                        self.assertEqual(result.returncode, status, result.stderr)
                        if status:
                            self.assertIn("test plan Fixture excludes requested selector " + selector,
                                          result.stderr)

    def test_plan_honors_explicitly_selected_tests(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            plan = root / "Fixture.xctestplan"
            (root / "Fixture.swift").write_text(
                "final class FixtureTests: XCTestCase {\n"
                "    func testOpen() {}\n"
                "    func testClose() {}\n"
                "}\n"
                "final class OtherTests: XCTestCase {\n"
                "    func testOpen() {}\n"
                "}\n"
            )
            for target, other_target in (("DUNEUITests", "DUNEWatchUITests"),
                                         ("DUNEWatchUITests", "DUNEUITests")):
                command = [sys.executable, str(VERIFIER), "--check-plan", str(plan), "--target", target]
                cases = (
                    (None, [], "FixtureTests/testClose", 0),
                    (["FixtureTests/testOpen()"], [], "FixtureTests/testOpen", 0),
                    (["FixtureTests/testOpen"], [], "FixtureTests/testClose", 1),
                    (["FixtureTests/testOpen()"], [], "FixtureTests", 0),
                    (["OtherTests"], [], "FixtureTests", 1),
                    (["FixtureTests"], ["FixtureTests/testClose()"], "FixtureTests/testClose", 1),
                    (["FixtureTests"], ["FixtureTests/testClose()"], "FixtureTests", 0),
                    (["FixtureTests/testOpen()"], ["FixtureTests/testOpen"], "FixtureTests", 1),
                    ([], [], "FixtureTests/testOpen", 1),
                )
                for selected, skipped, suffix, status in cases:
                    with self.subTest(target=target, selected=selected, skipped=skipped, suffix=suffix):
                        target_entry = {"target": {"name": target}, "skippedTests": skipped}
                        if selected is not None:
                            target_entry["selectedTests"] = selected
                        plan.write_text(json.dumps({"testTargets": [
                            {"target": {"name": other_target}, "selectedTests": ["FixtureTests/testClose"]},
                            target_entry,
                        ]}))
                        selector = target + "/" + suffix
                        result = subprocess.run(command + ["--only", selector], text=True, capture_output=True)
                        self.assertEqual(result.returncode, status, result.stdout + result.stderr)
                        if status:
                            self.assertIn(f"test plan Fixture excludes requested selector {selector}",
                                          result.stderr)

    def test_missing_or_zero_count_fails(self) -> None:
        case = "Test Case '-[DUNEUITests.DashboardSmokeTests testLaunch]' passed\n"
        for log in (case, case + "Executed 0 tests, with 0 failures\n"):
            with self.subTest(log=log):
                self.assertNotEqual(self.verify(log).returncode, 0)

    def test_final_zero_or_failure_count_fails(self) -> None:
        case = "Test Case '-[DUNEUITests.DashboardSmokeTests testLaunch]' passed\n"
        for ending in ("Executed 0 tests, with 0 failures\n",
                       "Executed 1 test, with 1 failure\n"):
            with self.subTest(ending=ending):
                log = case + "Executed 1 test, with 0 failures\n" + ending
                self.assertNotEqual(self.verify(log).returncode, 0)

    def test_final_skipped_summary_is_authoritative(self) -> None:
        case = "Test Case '-[DUNEUITests.DashboardSmokeTests testLaunch]' passed\n"
        success = case + "Executed 3 tests, with 1 test skipped and 0 failures (0 unexpected)\n"
        self.assertEqual(self.verify(success).returncode, 0)
        failed = (case + "Executed 3 tests, with 0 failures\n"
                  "Executed 3 tests, with 1 test skipped and 1 failure (0 unexpected)\n")
        self.assertNotEqual(self.verify(failed).returncode, 0)

    def test_started_or_failed_case_is_not_execution_evidence(self) -> None:
        for status in ("started", "failed"):
            with self.subTest(status=status):
                log = (f"Test Case '-[DUNEUITests.DashboardSmokeTests testLaunch]' {status}\n"
                       "Executed 1 test, with 0 failures\n")
                self.assertNotEqual(self.verify(log).returncode, 0)

    def test_diagnostics_cannot_supply_pass_or_count_records(self) -> None:
        summary = "Executed 1 test, with 0 failures (0 unexpected)\n"
        prefix = "2026-12-04 05:00:00.000 DUNE[123:456] diagnostic: "
        for target in ("DUNEUITests", "DUNEWatchUITests"):
            selector = f"{target}/ExampleTests/testOpen"
            for case in (f"Test Case '-[{target}.ExampleTests testOpen]' passed\n",
                         f"Test Case '{target}.ExampleTests.testOpen()' passed\n"):
                for log in (prefix + case + prefix + summary,
                            prefix + case + summary,
                            case + prefix + summary,
                            case.replace("passed", "passedWithIssues") + summary):
                    with self.subTest(target=target, log=log):
                        run = self.verify(log, "--target", target, "--only", selector)
                        self.assertEqual(run.returncode, 1, run.stdout + run.stderr)

    def test_diagnostic_count_cannot_replace_xctest_summary(self) -> None:
        log = ("Test Case 'DUNEWatchUITests.ExampleTests.testOpen()' passed (1.250 seconds).\n"
               "\t Executed 2 tests, with 1 test skipped and 0 failures (0 unexpected) "
               "in 1.250 (1.300) seconds\n"
               "DUNE diagnostic: Executed 0 tests, with 0 failures\n")
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "result.json"
            run = self.verify(log, "--target", "DUNEWatchUITests",
                              "--only", "DUNEWatchUITests/ExampleTests/testOpen",
                              "--result-json", str(output))
            self.assertEqual(run.returncode, 0, run.stdout + run.stderr)
            receipt = json.loads(output.read_text())
            self.assertEqual(receipt["counts"],
                             {"executed": 2, "passed": 1, "skipped": 1, "failed": 0})
            self.assertEqual(receipt["passed_cases"], 1)

    def test_unknown_execution_fails(self) -> None:
        self.assertNotEqual(self.verify("Executed 1 test, with 0 failures\n").returncode, 0)

    def test_missing_requested_suite_or_method_fails(self) -> None:
        log = ("Test Case '-[DUNEUITests.DashboardSmokeTests testLaunch]' passed\n"
               "Executed 1 test, with 0 failures\n")
        self.assertEqual(self.verify(log, "--only", SMOKE).returncode, 0)
        self.assertNotEqual(self.verify(log, "--only", EXTRA).returncode, 0)
        self.assertNotEqual(self.verify(log, "--only", SMOKE + "/testMissing").returncode, 0)

    def test_partially_skipped_class_needs_a_passed_case(self) -> None:
        log = ("Test Case '-[DUNEUITests.DashboardSmokeTests testLaunch]' passed\n"
               "Executed 1 test, with 0 failures\n")
        suite = "DUNEUITests/DashboardSmokeTests"
        self.assertEqual(self.verify(log, "--only", suite,
                                     "--skip", suite + "/testUnused").returncode, 0)
        self.assertNotEqual(self.verify(log, "--only", EXTRA, "--skip", EXTRA).returncode, 0)

    def test_all_requested_class_cases_skipped_fails(self) -> None:
        log = ("Test Case '-[DUNEUITests.DashboardSmokeTests testLaunch]' passed\n"
               "Executed 1 test, with 0 failures\n")
        self.assertNotEqual(self.verify(log, "--only", EXTRA,
                                        "--skip", EXTRA + "/testPlaceholder").returncode, 0)

    def test_broad_selection_requires_a_passed_case_outside_skips(self) -> None:
        for target in ("DUNEUITests", "DUNEWatchUITests"):
            excluded_case = f"Test Case '-[{target}.ExcludedTests testOpen]' passed\n"
            eligible_case = f"Test Case '-[{target}.IncludedTests testOpen]' passed\n"
            for only in ([], ["--only", target]):
                for skip in (f"{target}/ExcludedTests", f"{target}/ExcludedTests/testOpen"):
                    with self.subTest(target=target, only=only, skip=skip):
                        with tempfile.TemporaryDirectory() as directory:
                            output = Path(directory) / "result.json"
                            args = ["--target", target, *only, "--skip", skip,
                                    "--result-json", str(output)]

                            failed_log = excluded_case + "Executed 1 test, with 0 failures\n"
                            run = self.verify(failed_log, *args)
                            self.assertEqual(run.returncode, 1, run.stdout + run.stderr)
                            receipt = json.loads(output.read_text())
                            self.assertEqual(receipt["status"], "failed")
                            self.assertEqual(receipt["passed_cases"], 1)
                            self.assertIn("all identifiable passed UI test cases match skipped selectors",
                                          receipt["failures"])

                            passed_log = (excluded_case + eligible_case
                                          + "Executed 2 tests, with 0 failures\n")
                            run = self.verify(passed_log, *args)
                            self.assertEqual(run.returncode, 0, run.stderr)
                            receipt = json.loads(output.read_text())
                            self.assertEqual(receipt["status"], "passed")
                            self.assertEqual(receipt["passed_cases"], 2)

    def test_result_json_rejects_input_log_and_aliases(self) -> None:
        content = (b"Test Case '-[DUNEUITests.ExampleTests testOpen]' passed\n"
                   b"Executed 1 test, with 0 failures\n")
        for alias in ("same path", "symlink", "hard link"):
            with self.subTest(alias=alias), tempfile.TemporaryDirectory() as directory:
                base = Path(directory)
                log = base / "input.log"
                log.write_bytes(content)
                destination = log
                if alias == "symlink":
                    log = base / "linked.log"
                    log.symlink_to(destination.name)
                elif alias == "hard link":
                    destination = base / "linked.json"
                    os.link(log, destination)
                run = subprocess.run(
                    [sys.executable, str(VERIFIER), "--log", str(log),
                     "--result-json", str(destination)],
                    text=True, capture_output=True,
                )
                self.assertEqual(run.returncode, 1, run.stdout + run.stderr)
                self.assertIn("--result-json must refer to a different file than --log", run.stderr)
                self.assertEqual(log.read_bytes(), content)
                self.assertTrue(destination.samefile(log))
                if alias == "symlink":
                    self.assertTrue(log.is_symlink())

    def test_result_json_rejects_same_missing_path(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            log = Path(directory) / "missing.log"
            run = subprocess.run(
                [sys.executable, str(VERIFIER), "--log", str(log), "--result-json", str(log)],
                text=True, capture_output=True,
            )
            self.assertEqual(run.returncode, 1, run.stdout + run.stderr)
            self.assertIn("--result-json must refer to a different file than --log", run.stderr)
            self.assertFalse(log.exists())

    def test_result_json_is_atomic_and_fails_closed(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            base = Path(directory)
            log = base / "ui.log"
            output = base / "nested" / "ui.result.json"
            selector = "DUNEUITests/DashboardSmokeTests/testAppLaunchesOnDashboard"
            log.write_text("Test Case '-[DUNEUITests.DashboardSmokeTests testAppLaunchesOnDashboard]' passed\n"
                           "Executed 2 tests, with 1 test skipped and 0 failures\n")
            skip = "DUNEUITests/UnusedTests/testUnused"
            command = [sys.executable, str(VERIFIER), "--log", str(log), "--only", selector,
                       "--skip", skip, "--result-json", str(output)]
            self.assertEqual(subprocess.run(command, capture_output=True).returncode, 0)
            data = json.loads(output.read_text())
            self.assertEqual(data["status"], "passed")
            self.assertEqual(data["counts"], {"executed": 2, "passed": 1, "skipped": 1, "failed": 0})
            self.assertEqual(data["passed_cases"], 1)
            self.assertEqual(data["log_path"], str(log.resolve()))
            self.assertEqual(data["requested_selectors"], [selector])
            self.assertEqual(data["skipped_selectors"], [skip])
            self.assertEqual(data["evidence_scope"],
                             {"kind": "selector_execution", "complete_test_inventory": False})
            self.assertEqual(list(output.parent.glob(".*.json.*")), [])

            log.write_text("Executed 0 tests, with 0 failures\n")
            self.assertEqual(subprocess.run(command, capture_output=True).returncode, 1)
            data = json.loads(output.read_text())
            self.assertEqual(data["status"], "failed")
            self.assertEqual(data["required_selectors_missing"], [selector])

    def test_watch_target_requires_watch_case_and_exit_zero(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            log = Path(directory) / "watch.log"
            output = Path(directory) / "watch.json"
            watch = "DUNEWatchUITests/WatchHomeSmokeTests/testHomeRenders"
            log.write_text("Test Case '-[DUNEUITests.WatchHomeSmokeTests testHomeRenders]' passed\n"
                           "Executed 1 test, with 0 failures\n")
            command = [sys.executable, str(VERIFIER), "--log", str(log), "--target", "DUNEWatchUITests",
                       "--only", watch, "--result-json", str(output)]
            self.assertEqual(subprocess.run(command, capture_output=True).returncode, 1)
            self.assertEqual(json.loads(output.read_text())["required_selectors_missing"], [watch])
            log.write_text("Test Case '-[DUNEWatchUITests.WatchHomeSmokeTests testHomeRenders]' passed\n"
                           "Executed 1 test, with 0 failures\n")
            self.assertEqual(subprocess.run(command, capture_output=True).returncode, 0)
            self.assertEqual(subprocess.run(command + ["--exit-status", "65"], capture_output=True).returncode, 1)
            self.assertEqual(json.loads(output.read_text())["run_exit_status"], 65)


class RunnerIntegrationTests(unittest.TestCase):
    def run_explicit_device_fixture(self, devices: dict, requested: str = DUO_UDID,
                                    list_failure: bool = False, *, dedicated: bool = False,
                                    unowned: bool = False) -> tuple[subprocess.CompletedProcess[str], list[str], list[str]]:
        with tempfile.TemporaryDirectory() as directory:
            base = Path(directory)
            fake_bin = fake_runner_tools(base)
            calls = base / "simctl.calls"
            build_calls = base / "xcodebuild.calls"
            device_json = base / "devices.json"
            device_json.write_text(json.dumps({"devices": devices}))
            xcrun = fake_bin / "xcrun"
            xcrun.write_text("#!/bin/sh\n"
                             "echo \"$*\" >> \"$FAKE_SIMCTL_CALLS\"\n"
                             "if [ \"$1 $2 $3 $4\" = 'simctl list devices available' ]; then\n"
                             "  if [ \"$FAKE_LIST_FAILURE\" = 1 ]; then exit 1; fi\n"
                             "  cat \"$FAKE_DEVICES_JSON\"; exit 0\n"
                             "fi\n"
                             "if [ \"$1 $2 $3\" = 'simctl list devices' ]; then\n"
                             "  echo \"$FAKE_REQUESTED_UDID (Booted)\"; exit 0\n"
                             "fi\n"
                             "exit 0\n")
            xcrun.chmod(0o755)
            xcodebuild = fake_bin / "xcodebuild"
            xcodebuild.write_text("#!/bin/sh\necho \"$*\" >> \"$FAKE_BUILD_CALLS\"\n"
                                  "echo \"Test Case '-[DUNEUITests.DashboardSmokeTests testAppLaunchesOnDashboard]' passed\"\n"
                                  "echo 'Executed 1 test, with 0 failures'\n")
            xcodebuild.chmod(0o755)
            log = base / "test.log"
            env = {**os.environ, "PATH": str(fake_bin) + os.pathsep + os.environ["PATH"],
                   "DUNE_SIM_TEST_LOCK_FD": "fixture", "FAKE_SIMCTL_CALLS": str(calls),
                   "FAKE_BUILD_CALLS": str(build_calls), "FAKE_DEVICES_JSON": str(device_json),
                   "FAKE_REQUESTED_UDID": requested,
                   "DUNE_REQUIRE_OWNED_SIMULATOR": "1" if dedicated else "0",
                   "FAKE_UNOWNED_SIMULATOR": "1" if unowned else "0",
                   "FAKE_LIST_FAILURE": "1" if list_failure else "0"}
            result = subprocess.run(["bash", str(RUNNER), "--no-regen", "--no-stream-log",
                                     "--log-file", str(log), "--simulator-udid", requested,
                                     "--only-testing", "DUNEUITests/DashboardSmokeTests"],
                                    cwd=ROOT, env=env, text=True, capture_output=True, timeout=20)
            return result, calls.read_text().splitlines() if calls.exists() else [], \
                build_calls.read_text().splitlines() if build_calls.exists() else []

    def test_explicit_ios_device_never_clones_or_falls_back(self) -> None:
        devices = {"com.apple.CoreSimulator.SimRuntime.iOS-27-1":
                   [{"udid": DUO_UDID, "name": "DUNE Duo Visual Audit", "isAvailable": True}]}
        result, simctl_calls, build_calls = self.run_explicit_device_fixture(devices)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(len(build_calls), 1)
        self.assertIn("-destination id=" + DUO_UDID, build_calls[0])
        self.assertNotIn("clone", " ".join(simctl_calls))
        self.assertTrue(any(call == "simctl boot " + DUO_UDID for call in simctl_calls))

    def test_dedicated_ui_runner_rejects_unowned_explicit_device_before_boot(self) -> None:
        devices = {"com.apple.CoreSimulator.SimRuntime.iOS-27-1":
                   [{"udid": DUO_UDID, "name": "DUNE Duo Visual Audit", "state": "Booted", "isAvailable": True}]}
        result, simctl_calls, build_calls = self.run_explicit_device_fixture(devices, dedicated=True, unowned=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(build_calls, [])
        self.assertFalse(any(call.startswith("simctl boot ") for call in simctl_calls))

    def test_missing_unavailable_or_non_ios_device_fails_closed(self) -> None:
        cases = [
            {},
            {"com.apple.CoreSimulator.SimRuntime.iOS-27-1":
             [{"udid": DUO_UDID, "name": "DUNE Duo Visual Audit", "isAvailable": False}]},
            {"com.apple.CoreSimulator.SimRuntime.watchOS-27-1":
             [{"udid": DUO_UDID, "name": "Watch", "isAvailable": True}]},
        ]
        for devices in cases:
            with self.subTest(devices=devices):
                result, simctl_calls, build_calls = self.run_explicit_device_fixture(devices)
                self.assertEqual(result.returncode, 2, result.stderr)
                self.assertIn("unavailable", result.stderr)
                self.assertEqual(build_calls, [])
                self.assertEqual(simctl_calls, ["simctl list devices available -j"])
        result, simctl_calls, build_calls = self.run_explicit_device_fixture({}, list_failure=True)
        self.assertEqual(result.returncode, 2, result.stderr)
        self.assertEqual(build_calls, [])
        self.assertEqual(simctl_calls, ["simctl list devices available -j"])

    def test_default_and_smoke_plan_preflight_controls_simulator_access(self) -> None:
        for runner, target in ((RUNNER, "DUNEUITests"), (WATCH_RUNNER, "DUNEWatchUITests")):
            with self.subTest(runner=runner.name), tempfile.TemporaryDirectory() as directory:
                root = Path(directory)
                fake_bin = fake_runner_tools(root)
                fixture_runner = root / "scripts" / runner.name
                shutil.copytree(ROOT / "scripts/lib", root / "scripts/lib")
                shutil.copy2(runner, fixture_runner)
                (root / "DUNE/DUNE.xcodeproj").mkdir(parents=True)
                xcodebuild = fake_bin / "xcodebuild"
                xcodebuild.write_text("#!/bin/sh\nexit 1\n")
                xcodebuild.chmod(0o755)
                plan_root = root / target
                plan_root.mkdir()
                (plan_root / f"{target}-Full.xctestplan").write_text(json.dumps({
                    "testTargets": [{"target": {"name": target}, "selectedTests": []}],
                }))
                smoke_suite = "DashboardSmokeTests" if runner == RUNNER else "WatchHomeSmokeTests"
                (plan_root / f"{target}-PR.xctestplan").write_text(json.dumps({
                    "testTargets": [{"target": {"name": target}, "selectedTests": ["OtherTests"]}],
                }))
                (plan_root / "FixtureTests.swift").write_text(
                    f"final class {smoke_suite}: XCTestCase {{\n"
                    "    func testSmoke() {}\n"
                    "}\n"
                    "final class OtherTests: XCTestCase {\n"
                    "    func testOther() {}\n"
                    "}\n"
                )
                calls = root / "simulator-calls"
                xcrun = fake_bin / "xcrun"
                xcrun.write_text('#!/bin/sh\nprintf "%s\\n" "$*" >> "$SIMULATOR_CALLS"\nexit 1\n')
                xcrun.chmod(0o755)
                env = {**os.environ, "PATH": str(fake_bin) + os.pathsep + os.environ["PATH"],
                       "DUNE_UI_WATCHDOG_ACTIVE": "1", "DUNE_SIM_TEST_LOCK_FD": "fixture",
                       "SIMULATOR_CALLS": str(calls)}
                (plan_root / "PartialSmoke.xctestplan").write_text(json.dumps({
                    "testTargets": [{"target": {"name": target}, "selectedTests": [smoke_suite]}],
                }))
                second_smoke_suite = ("LifeSmokeTests" if runner == RUNNER
                                      else "WatchWorkoutStartSmokeTests")
                (plan_root / f"{second_smoke_suite}.swift").write_text(
                    f"final class {second_smoke_suite}: XCTestCase {{\n"
                    "    func testStart() {}\n"
                    "}\n"
                )
                (plan_root / "Mixed.xctestplan").write_text(json.dumps({
                    "testTargets": [{"target": {"name": target},
                                     "selectedTests": [smoke_suite, second_smoke_suite, "OtherTests"]}],
                }))
                smoke = f"{target}/{smoke_suite}"
                fixture_plan = ["--test-plan", "PartialSmoke"]
                no_cases = "skip selectors exclude all requested tests"
                cases = [
                    ([], f"test plan {target}-Full excludes requested selector {target}"),
                    (["--smoke"], f"test plan {target}-PR excludes all requested smoke tests"),
                    (["--smoke", *fixture_plan], None),
                    ([*fixture_plan, "--skip-testing", target], no_cases),
                    (["--smoke", *fixture_plan, "--skip-testing", smoke], no_cases),
                    ([*fixture_plan, "--only-testing", smoke, "--skip-testing", f"{smoke}/testSmoke"], no_cases),
                    ([*fixture_plan, "--skip-testing", f"{target}/OtherTests"], None),
                ]
                other = f"{target}/OtherTests"
                mixed_plan = ["--test-plan", "Mixed"]
                both_suites = [*mixed_plan, "--only-testing", smoke, "--only-testing", other]
                no_suite_cases = f"skip selectors exclude all tests for requested suite {smoke}"
                cases.extend([
                    (both_suites, None),
                    (["--smoke", *mixed_plan], None),
                    (["--smoke", *mixed_plan, "--skip-testing", smoke], no_suite_cases),
                    (["--smoke", *mixed_plan, "--skip-testing", f"{smoke}/testSmoke"], no_suite_cases),
                    ([*both_suites, "--skip-testing", smoke], no_suite_cases),
                    ([*both_suites, "--skip-testing", f"{smoke}/testSmoke"], no_suite_cases),
                    ([*mixed_plan, "--only-testing", f"{smoke}/testSmoke", "--only-testing", other,
                      "--skip-testing", smoke], None),
                ])
                if runner == RUNNER:
                    automatic_skip = f"{target}/ActivitySmokeTests/testPullToRefreshShowsWaveIndicator"
                    (plan_root / "DefaultSkip.xctestplan").write_text(json.dumps({
                        "testTargets": [{"target": {"name": target},
                                         "selectedTests": ["ActivitySmokeTests", smoke_suite]}],
                    }))
                    (plan_root / "ActivitySmokeTests.swift").write_text(
                        "final class ActivitySmokeTests: XCTestCase {\n"
                        "    func testPullToRefreshShowsWaveIndicator() {}\n"
                        "}\n"
                    )
                    smoke_plan = ["--smoke", "--test-plan", "DefaultSkip",
                                  "--skip-testing", smoke]
                    cases.extend([
                        (smoke_plan, no_cases),
                        (["--smoke", "--test-plan", "DefaultSkip", "--only-testing", automatic_skip], None),
                    ])
                for args, error in cases:
                    with self.subTest(args=args):
                        calls.unlink(missing_ok=True)
                        run = subprocess.run(["bash", str(fixture_runner), "--no-regen", "--log-file",
                                              str(root / "output.log"), *args], cwd=root, env=env,
                                             text=True, capture_output=True, timeout=10)
                        if error is None:
                            self.assertTrue(calls.exists(), run.stderr)
                        else:
                            self.assertFalse(calls.exists(), run.stderr)
                            self.assertEqual(run.returncode, 1, run.stderr)
                            self.assertIn(error, run.stderr)

    def test_preflight_failure_invalidates_old_receipt_for_both_runners(self) -> None:
        for runner, target in ((RUNNER, "DUNEUITests"), (WATCH_RUNNER, "DUNEWatchUITests")):
            for arguments in (("--only-testing", target + "/Bad-Selector"),
                              ("--test-plan", "NoSuchPlan")):
                with self.subTest(runner=runner.name, arguments=arguments):
                    with tempfile.TemporaryDirectory() as directory:
                        fake_bin = fake_runner_tools(Path(directory))
                        log = Path(directory) / "old log.log"
                        receipt = Path(str(log) + ".result.json")
                        receipt.write_text('{"status":"passed"}')
                        run = subprocess.run(["bash", str(runner), "--no-regen", "--log-file",
                                              str(log), *arguments], cwd=ROOT,
                                             env={**os.environ, "DUNE_SIM_TEST_LOCK_FD": "fixture",
                                                  "PATH": str(fake_bin) + os.pathsep + os.environ["PATH"]},
                                             text=True, capture_output=True, timeout=10)
                        self.assertNotEqual(run.returncode, 0)
                        self.assertFalse(receipt.exists(), run.stderr)

    def test_ios_dry_run_keeps_prior_receipt(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            log = Path(directory) / "old log.log"
            receipt = Path(str(log) + ".result.json")
            receipt.write_text('{"status":"passed"}')
            run = subprocess.run(["bash", str(RUNNER), "--dry-run", "--log-file", str(log)],
                                 cwd=ROOT, text=True, capture_output=True, timeout=10)
            self.assertEqual(run.returncode, 0, run.stderr)
            self.assertEqual(receipt.read_text(), '{"status":"passed"}')

    def run_fixture(self, runner: Path, log_text: str, target: str, selector: str | None,
                    exit_code: int = 0, *extra: str, stream: bool = False,
                    tee_script: str | None = None, previous_log: str | None = None
                    ) -> tuple[subprocess.CompletedProcess[str], dict | None]:
        with tempfile.TemporaryDirectory() as directory:
            base = Path(directory)
            fake_bin = fake_runner_tools(base)
            fixture = base / "fixture.log"
            fixture.write_text(log_text)
            actions = base / "simulator-actions"
            reset_done = base / "reset-done"
            if runner == WATCH_RUNNER:
                source_id = "11111111-2222-3333-4444-555555555555"
                clone_id = "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"
                name = "Apple Watch Fixture"
                suffix = f"-wt-{ROOT.name}-{ROOT.parent.name}-{hashlib.sha256(str(ROOT).encode()).hexdigest()[:12]}"
                devices = {"devices": {"com.apple.CoreSimulator.SimRuntime.watchOS-27-0": [
                    {"udid": source_id, "name": name, "state": "Shutdown", "isAvailable": True},
                    {"udid": clone_id, "name": name + suffix, "state": "Booted", "isAvailable": True},
                ]}}
                (base / "before.json").write_text(json.dumps(devices))
                devices["devices"]["com.apple.CoreSimulator.SimRuntime.watchOS-27-0"][1]["name"] = "Fixture Clone"
                (base / "after.json").write_text(json.dumps(devices))
                (fake_bin / "xcrun").write_text(
                    '#!/bin/sh\ncase "$2" in\n'
                    'list) if [ -e "$FAKE_RESET_DONE" ]; then cat "$FAKE_AFTER"; '
                    'else cat "$FAKE_BEFORE"; fi ;;\n'
                    f'clone) printf "clone\\n" >> "$FAKE_ACTIONS"; echo {clone_id} ;;\n'
                    '*) exit 0 ;;\nesac\n')
            else:
                (fake_bin / "xcrun").write_text("#!/bin/sh\necho '{\"devices\":{}}'\n")
            (fake_bin / "xcodebuild").write_text("#!/bin/sh\ncat \"$FAKE_TEST_LOG\"\nexit \"$FAKE_TEST_EXIT\"\n")
            if tee_script is not None:
                (fake_bin / "tee").write_text(tee_script)
            for fake in fake_bin.iterdir():
                fake.chmod(0o755)
            log = base / "output with spaces.log"
            result = Path(str(log) + ".result.json")
            if previous_log is not None:
                log.write_text(previous_log)
                result.write_text(json.dumps({"target": target, "status": "passed"}))
            env = {**os.environ, "PATH": str(fake_bin) + os.pathsep + os.environ["PATH"],
                   "FAKE_TEST_LOG": str(fixture), "FAKE_TEST_EXIT": str(exit_code),
                   "FAKE_ACTIONS": str(actions), "FAKE_RESET_DONE": str(reset_done),
                   "FAKE_BEFORE": str(base / "before.json"), "FAKE_AFTER": str(base / "after.json"),
                   "DUNE_SIM_TEST_LOCK_FD": "fixture"}
            stream_flag = "--stream-log" if stream else "--no-stream-log"
            args = ["bash", str(runner), "--no-regen", stream_flag, "--log-file", str(log)]
            if selector:
                args += ["--only-testing", selector]
            args += list(extra)
            run = subprocess.run(args,
                                 cwd=ROOT, env=env, text=True, capture_output=True, timeout=30)
            receipt = json.loads(result.read_text()) if result.exists() else None
            if receipt is not None:
                self.assertEqual(receipt["target"], target)
            if runner == WATCH_RUNNER:
                self.assertEqual(actions.read_text().splitlines(), ["reset", "clone"], run.stderr)
            return run, receipt

    def test_streaming_log_failure_never_produces_result_receipt(self) -> None:
        for runner, selector in (
            (RUNNER, "DUNEUITests/DashboardSmokeTests/testAppLaunchesOnDashboard"),
            (WATCH_RUNNER, "DUNEWatchUITests/WatchHomeSmokeTests/testHomeRenders"),
        ):
            target, suite, method = selector.split("/")
            passing_log = (
                f"Test Case '-[{target}.{suite} {method}]' passed\n"
                "Executed 1 test, with 0 failures\n"
            )
            for exit_code in (0, 65):
                for write_partial in (True, False):
                    with self.subTest(runner=runner.name, exit_code=exit_code, write_partial=write_partial):
                        writer = "sed -n '1,2p' > \"$1\"" if write_partial else "cat >/dev/null"
                        run, receipt = self.run_fixture(
                            runner, passing_log + "Unstored diagnostic\n", target, selector, exit_code,
                            stream=True, tee_script=f"#!/bin/sh\n{writer}\nexit 23\n",
                            previous_log=None if write_partial else passing_log,
                        )
                        self.assertEqual(run.returncode, exit_code or 23, run.stdout + run.stderr)
                        self.assertIsNone(receipt)
                        self.assertIn(f"tee exit 23, xcodebuild exit {exit_code}", run.stderr)
                        self.assertIn("output with spaces.log", run.stderr)
                        self.assertNotIn("Executed 1", run.stdout)

    def test_streaming_with_complete_log_retains_xcode_result(self) -> None:
        for runner, selector in (
            (RUNNER, "DUNEUITests/DashboardSmokeTests/testAppLaunchesOnDashboard"),
            (WATCH_RUNNER, "DUNEWatchUITests/WatchHomeSmokeTests/testHomeRenders"),
        ):
            target, suite, method = selector.split("/")
            log = (
                f"Test Case '-[{target}.{suite} {method}]' passed\n"
                "Executed 1 test, with 0 failures\n"
            )
            for exit_code in (0, 65):
                with self.subTest(runner=runner.name, exit_code=exit_code):
                    run, receipt = self.run_fixture(runner, log, target, selector, exit_code, stream=True)
                    self.assertEqual(run.returncode, exit_code, run.stdout + run.stderr)
                    self.assertIsNotNone(receipt)
                    self.assertEqual(receipt["status"], "failed" if exit_code else "passed")
                    self.assertEqual(receipt["run_exit_status"], exit_code)

    def test_watch_query_error_stops_before_xcodebuild(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            base = Path(directory)
            fake_bin = fake_runner_tools(base)
            marker = base / "xcodebuild-called"
            (fake_bin / "xcrun").write_text("#!/bin/sh\nexit 1\n")
            (fake_bin / "xcodebuild").write_text('#!/bin/sh\ntouch "$FAKE_BUILD_MARKER"\n')
            for fake in fake_bin.iterdir():
                fake.chmod(0o755)
            run = subprocess.run(
                ["bash", str(WATCH_RUNNER), "--no-regen", "--smoke", "--log-file", str(base / "watch.log")],
                cwd=ROOT, env={**os.environ, "PATH": str(fake_bin) + os.pathsep + os.environ["PATH"],
                               "DUNE_SIM_TEST_LOCK_FD": "fixture", "FAKE_BUILD_MARKER": str(marker)},
                text=True, capture_output=True, timeout=15,
            )
            self.assertEqual(run.returncode, 2, run.stderr)
            self.assertFalse(marker.exists())
            self.assertIn("Could not query", run.stderr)

    def test_ios_runner_writes_passed_receipt(self) -> None:
        selector = "DUNEUITests/DashboardSmokeTests/testAppLaunchesOnDashboard"
        log = "Test Case '-[DUNEUITests.DashboardSmokeTests testAppLaunchesOnDashboard]' passed\nExecuted 1 test, with 0 failures\n"
        run, receipt = self.run_fixture(RUNNER, log, "DUNEUITests", selector)
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertEqual(receipt["status"], "passed")

    def test_watch_non_test_selectors_fail_before_simulator_preparation(self) -> None:
        cases = (
            ("DUNEWatchUITests/WatchWorkoutMenuUITests/openWorkoutMenu", "unknown UI test method"),
            ("DUNEWatchUITests/WatchUITestBaseCase", "unknown UI test suite"),
        )
        for selector, expected_error in cases:
            with self.subTest(selector=selector):
                with tempfile.TemporaryDirectory() as directory:
                    root = Path(directory)
                    fake_bin = fake_runner_tools(root)
                    marker = root / "xcrun-called"
                    simctl = fake_bin / "xcrun"
                    simctl.write_text(f"#!/bin/sh\ntouch '{marker}'\nexit 1\n")
                    simctl.chmod(0o755)
                    result = subprocess.run(
                        ["bash", str(WATCH_RUNNER), "--no-regen", "--log-file", str(root / "watch.log"),
                         "--only-testing", selector],
                        cwd=ROOT, env={**os.environ, "DUNE_SIM_TEST_LOCK_FD": "fixture",
                                       "PATH": str(fake_bin) + os.pathsep + os.environ["PATH"]},
                        text=True, capture_output=True, timeout=15,
                    )
                    self.assertFalse(marker.exists(), result.stdout)
                    self.assertEqual(result.returncode, 1, result.stderr)
                    self.assertIn(expected_error, result.stderr)

    def test_watch_runner_rejects_missing_smoke_selector(self) -> None:
        selector = "DUNEWatchUITests/WatchHomeSmokeTests/testHomeRenders"
        log = "Test Case '-[DUNEWatchUITests.OtherTests testOther]' passed\nExecuted 1 test, with 0 failures\n"
        run, receipt = self.run_fixture(WATCH_RUNNER, log, "DUNEWatchUITests", selector)
        self.assertEqual(run.returncode, 1, run.stderr)
        self.assertEqual(receipt["required_selectors_missing"], [selector])

    def test_watch_smoke_requires_both_suites(self) -> None:
        log = "Test Case '-[DUNEWatchUITests.WatchHomeSmokeTests testHomeRenders]' passed\nExecuted 1 test, with 0 failures\n"
        run, receipt = self.run_fixture(WATCH_RUNNER, log, "DUNEWatchUITests", None, 0, "--smoke")
        self.assertEqual(run.returncode, 1, run.stderr)
        self.assertEqual(receipt["required_selectors_missing"],
                         ["DUNEWatchUITests/WatchWorkoutStartSmokeTests"])

    def test_watch_runner_preserves_xcodebuild_exit(self) -> None:
        selector = "DUNEWatchUITests/WatchHomeSmokeTests/testHomeRenders"
        run, receipt = self.run_fixture(WATCH_RUNNER, "error: simulator disconnected\n",
                                        "DUNEWatchUITests", selector, 65)
        self.assertEqual(run.returncode, 65)
        self.assertEqual(receipt["run_exit_status"], 65)
        self.assertEqual(receipt["status"], "failed")


class SimulatorVersionFloorTests(unittest.TestCase):
    """Execute each runner's real selector against mixed and legacy-only runtimes."""

    def select(self, runner: Path, platform: str, include_27: bool) -> str:
        source = runner.read_text()
        if runner == UNIT_RUNNER:
            start = source.index("resolve_sim_destination() {")
            end = source.index('\npreboot_from_destination() {', start)
            name = "iPhone 17" if platform == "iOS" else "Apple Watch Series 11 (46mm)"
            shell = source[start:end] + (
                f'\nresolve_sim_destination "{platform}" "{platform}-27-0" "{name}" "27.0" "27"\n'
            )
        else:
            start = source.index("DEVICE_INFO=$(_simctl_bounded 30 list devices available -j")
            end = source.index("\nRESOLVED_", start)
            setting = ('SIMULATOR_NAME="iPhone 17"; SIMULATOR_OS="27.0"\n'
                       if platform == "iOS" else
                       'WATCH_SIM_NAME="Apple Watch Series 11 (46mm)"; WATCH_SIM_OS="27.0"\n')
            shell = ('_simctl_bounded() { shift; xcrun simctl "$@"; }\n'
                     + setting + source[start:end] + '\nprintf "%s" "$DEVICE_INFO"\n')

        legacy_name = "iPhone 17" if platform == "iOS" else "Apple Watch Series 11 (46mm)"
        modern_name = "iPhone 18 Pro" if platform == "iOS" else "Apple Watch Series 12 (46mm)"
        legacy_id = "11111111-1111-1111-1111-111111111111"
        modern_id = "22222222-2222-2222-2222-222222222222"
        devices = {f"com.apple.CoreSimulator.SimRuntime.{platform}-26-2": [
            {"name": legacy_name, "udid": legacy_id, "isAvailable": True}
        ]}
        if include_27:
            devices[f"com.apple.CoreSimulator.SimRuntime.{platform}-27-0"] = [
                {"name": modern_name, "udid": modern_id, "isAvailable": True}
            ]

        with tempfile.TemporaryDirectory() as directory:
            base = Path(directory)
            fixture = base / "devices.json"
            fixture.write_text(json.dumps({"devices": devices}))
            xcrun = base / "xcrun"
            xcrun.write_text('#!/bin/sh\ncat "$FAKE_DEVICES_JSON"\n')
            xcrun.chmod(0o755)
            result = subprocess.run(["bash", "-c", shell], cwd=ROOT,
                                    env={**os.environ, "PATH": str(base) + os.pathsep + os.environ["PATH"],
                                         "FAKE_DEVICES_JSON": str(fixture)},
                                    text=True, capture_output=True, timeout=10)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertNotIn(legacy_id, result.stdout)
            return result.stdout.strip()

    def test_mixed_runtimes_select_27_for_all_runners(self) -> None:
        for runner, platform in ((UNIT_RUNNER, "iOS"), (UNIT_RUNNER, "watchOS"),
                                 (RUNNER, "iOS"), (WATCH_RUNNER, "watchOS")):
            with self.subTest(runner=runner.name, platform=platform):
                choice = self.select(runner, platform, include_27=True)
                self.assertIn("22222222-2222-2222-2222-222222222222", choice)

    def test_legacy_only_runtimes_never_select_26(self) -> None:
        for runner, platform in ((UNIT_RUNNER, "iOS"), (UNIT_RUNNER, "watchOS"),
                                 (RUNNER, "iOS"), (WATCH_RUNNER, "watchOS")):
            with self.subTest(runner=runner.name, platform=platform):
                choice = self.select(runner, platform, include_27=False)
                if runner == UNIT_RUNNER:
                    self.assertIn("OS=27.0", choice)
                else:
                    self.assertEqual(choice, "")


if __name__ == "__main__":
    unittest.main()
