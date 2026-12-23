"""Subprocess contracts for the unit runner without simulator or xcodebuild launches."""

from __future__ import annotations

from collections import Counter
import json
import os
from pathlib import Path
import runpy
import shlex
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[2]
RUNNER = ROOT / "scripts/test-unit.sh"
IOS = "DUNETests/CalculateConditionScoreUseCaseTests"
WATCH = "DUNEWatchTests/WatchRPEEstimatorTests"


def option_values(command: list[str], flag: str) -> list[str]:
    return [command[i + 1] for i, item in enumerate(command[:-1]) if item == flag]


class UnitRunnerTests(unittest.TestCase):
    def dry_run(
        self, *args: str, env_overrides: dict[str, str] | None = None
    ) -> tuple[subprocess.CompletedProcess[str], list[list[str]]]:
        env = dict(os.environ)
        for key in ("DAILVE_WATCH_DESTINATION", "DUNE_WATCH_SIM_NAME", "DUNE_WATCH_SIM_OS"):
            env.pop(key, None)
        env["DUNE_SIM_TEST_LOCK_FD"] = "invalid"
        env.update(env_overrides or {})
        result = subprocess.run(["bash", str(RUNNER), "--dry-run", *args], cwd=ROOT,
                                env=env,
                                capture_output=True, text=True, timeout=10)
        commands = [shlex.split(line.removeprefix("DRY_RUN_COMMAND="))
                    for line in result.stdout.splitlines() if line.startswith("DRY_RUN_COMMAND=")]
        return result, commands

    def test_default_keeps_both_suites_in_order(self) -> None:
        result, commands = self.dry_run()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual([option_values(command, "-scheme") for command in commands],
                         [["DUNETests"], ["DUNEWatchTests"]])
        self.assertEqual([option_values(command, "-only-testing") for command in commands],
                         [["DUNETests"], ["DUNEWatchTests"]])

    def test_watch_only_default_destination_uses_current_ci_device(self) -> None:
        result, commands = self.dry_run("--watch-only")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(len(commands), 1)
        self.assertEqual(option_values(commands[0], "-scheme"), ["DUNEWatchTests"])
        self.assertEqual(option_values(commands[0], "-only-testing"), ["DUNEWatchTests"])
        self.assertEqual(option_values(commands[0], "-destination"),
                         ["platform=watchOS Simulator,name=Apple Watch Series 12 (46mm),OS=27.0"])

    def test_watch_only_preserves_explicit_name_and_os(self) -> None:
        result, commands = self.dry_run("--watch-only", env_overrides={
            "DUNE_WATCH_SIM_NAME": "Apple Watch Ultra 4 (49mm)",
            "DUNE_WATCH_SIM_OS": "27.1"
        })
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(len(commands), 1)
        self.assertEqual(option_values(commands[0], "-scheme"), ["DUNEWatchTests"])
        self.assertEqual(option_values(commands[0], "-only-testing"), ["DUNEWatchTests"])
        self.assertEqual(option_values(commands[0], "-destination"),
                         ["platform=watchOS Simulator,name=Apple Watch Ultra 4 (49mm),OS=27.1"])

    def test_watch_only_full_destination_overrides_name_and_os(self) -> None:
        destination = "platform=watchOS Simulator,id=22222222-2222-2222-2222-222222222222"
        result, commands = self.dry_run("--watch-only", env_overrides={
            "DAILVE_WATCH_DESTINATION": destination,
            "DUNE_WATCH_SIM_NAME": "Apple Watch Ultra 4 (49mm)",
            "DUNE_WATCH_SIM_OS": "27.1"
        })
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(len(commands), 1)
        self.assertEqual(option_values(commands[0], "-scheme"), ["DUNEWatchTests"])
        self.assertEqual(option_values(commands[0], "-only-testing"), ["DUNEWatchTests"])
        self.assertEqual(option_values(commands[0], "-destination"), [destination])

    def test_uncompiled_ios_test_source_is_rejected(self) -> None:
        result, commands = self.dry_run("--only-testing", "DUNETests/PredictSleepDebtRecoveryUseCaseTests")
        self.assertEqual(result.returncode, 2)
        self.assertEqual(commands, [])

    def test_condition_score_detail_suite_is_selectable(self) -> None:
        result, commands = self.dry_run("--only-testing", "DUNETests/ConditionScoreDetailViewModelTests")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(option_values(commands[0], "-only-testing"),
                         ["DUNETests/ConditionScoreDetailViewModelTests"])

    def test_xctest_case_method_is_selectable(self) -> None:
        selector = "DUNETests/WorkoutTypeCorrectionStoreTests/testSetAndGetCorrectedTitle"
        result, commands = self.dry_run("--only-testing", selector)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(option_values(commands[0], "-only-testing"), [selector])

    def test_repeated_selectors_route_to_their_target(self) -> None:
        result, commands = self.dry_run("--only-testing", IOS, "--only-testing", IOS + "/scoreClamped",
                                        "--only-testing", WATCH)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual([option_values(command, "-only-testing") for command in commands],
                         [[IOS, IOS + "/scoreClamped"], [WATCH]])

    def test_selector_preflight_reads_each_requested_source_once(self) -> None:
        validator_path = ROOT / "scripts/lib/validate-unit-test-selectors.py"
        validator = runpy.run_path(str(validator_path))
        with tempfile.TemporaryDirectory() as temp:
            ios = Path(temp) / "ios"
            watch = Path(temp) / "watch"
            ios.mkdir()
            watch.mkdir()
            sources = {
                ios / "Suite.swift": "struct SharedTests { @Test func iosCase() {} }",
                ios / "Extension.swift": "extension SharedTests { @Test func extensionCase() {} }",
                watch / "Suite.swift": "struct SharedTests { @Test func watchCase() {} }",
            }
            for path, contents in sources.items():
                path.write_text(contents, encoding="utf-8")

            arguments = [
                str(validator_path),
                "DUNETests/SharedTests/iosCase",
                "DUNEWatchTests/SharedTests/watchCase",
                "DUNETests/SharedTests/extensionCase",
                "DUNETests/SharedTests",
            ]
            with patch.dict(validator["SOURCES"], DUNETests=(ios,), DUNEWatchTests=(watch,)):
                with patch.object(sys, "argv", arguments), patch.object(
                    Path, "read_text", autospec=True, side_effect=Path.read_text
                ) as read_source:
                    self.assertEqual(validator["main"](), 0)

            self.assertEqual(Counter(call.args[0] for call in read_source.call_args_list),
                             Counter(sources.keys()))

    def test_repeated_selection_reports_the_first_invalid_selector(self) -> None:
        first_invalid = IOS + "/watchCase"
        result, commands = self.dry_run(
            "--only-testing", WATCH,
            "--only-testing", first_invalid,
            "--only-testing", "DUNEWatchTests/UnknownSuite",
        )
        self.assertEqual(result.returncode, 2)
        self.assertEqual(commands, [])
        self.assertEqual(result.stderr.strip(), f"unknown unit test method: {first_invalid}")

    def test_single_target_selector_skips_other_suite(self) -> None:
        for mode, selector, scheme in (("--ios-only", IOS, "DUNETests"),
                                       ("--watch-only", WATCH, "DUNEWatchTests")):
            with self.subTest(mode=mode):
                result, commands = self.dry_run(mode, "--only-testing", selector)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(len(commands), 1)
                self.assertEqual(option_values(commands[0], "-scheme"), [scheme])
                self.assertEqual(option_values(commands[0], "-only-testing"), [selector])

    def test_invalid_selectors_fail_before_any_command(self) -> None:
        for args in (("--only-testing",), ("--only-testing", ""),
                     ("--only-testing", "--ios-only"),
                     ("--only-testing", "DUNETests/Full/ConditionScoreTests/extra"),
                     ("--only-testing", "DUNETests/Bad-Class"),
                     ("--only-testing", "DUNETests/UnknownSuite"),
                     ("--only-testing", "DUNETests/MockHRVService"),
                     ("--only-testing", "DUNETests/MockHRVService/fetchHRVSamples"),
                     ("--only-testing", IOS + "/unknownMethod"),
                     ("--only-testing", "DUNEWatchTests/RunningFeedbackSettingsTests/targetAlert"),
                     ("--watch-only", "--only-testing", IOS),
                     ("--ios-only", "--only-testing", WATCH),
                     ("--ios-only", "--watch-only")):
            with self.subTest(args=args):
                result, commands = self.dry_run(*args)
                self.assertEqual(result.returncode, 2)
                self.assertEqual(commands, [])

    def fake_run(self, directory: Path, *args: str, log_text: str = "Executed 1 test, with 0 failures\n",
                 build_exit: int = 0, with_boot: bool = False,
                 watch_lookup_exit: int = 0, tee_exit: int = 0, tee_writes_log: bool = True,
                 extra_env: dict | None = None) -> tuple[subprocess.CompletedProcess[str], list[list[str]]]:
        fake_bin = directory / "bin"
        fake_bin.mkdir()
        python = fake_bin / "python3"
        python.write_text("#!/bin/sh\n"
                          'case "$1:$3" in */simulator-test-lock.py:--verify) exit 0 ;; esac\n'
                          'case "$1" in */watch-simulator-preflight.py) echo "$2"; exit 0 ;; esac\n'
                          f'exec "{sys.executable}" "$@"\n')
        python.chmod(0o755)
        xcodegen = fake_bin / "xcodegen"
        xcodegen.write_text("#!/bin/sh\nexit 0\n")
        xcodegen.chmod(0o755)
        xcodebuild = fake_bin / "xcodebuild"
        xcodebuild.write_text(f"#!{sys.executable}\n"
                              "import json, os, sys\n"
                              "with open(os.environ['FAKE_ARGV'], 'a') as output:\n"
                              "    output.write(json.dumps(sys.argv[1:]) + '\\n')\n"
                              "if '-showdestinations' in sys.argv:\n"
                              "    scheme = sys.argv[sys.argv.index('-scheme') + 1]\n"
                              "    platform, udid = ('watchOS', 'BBBB-2222') if scheme == 'DUNEWatchTests' else ('iOS', 'AAAA-1111')\n"
                              "    print('Destinations compatible with the scheme:')\n"
                              "    print('{ platform:' + platform + ' Simulator, arch:arm64, id:' + udid + ', OS:27.0, name:Fixture }')\n"
                              "    sys.exit(0)\n"
                              "if os.environ.get('FAKE_EVENTS'):\n"
                              "    with open(os.environ['FAKE_EVENTS'], 'a') as output:\n"
                              "        prefix = 'build:' if sys.argv[1] == 'build-for-testing' else ''\n"
                              "        output.write(prefix + sys.argv[sys.argv.index('-scheme') + 1] + '\\n')\n"
                              "print(os.environ['FAKE_LOG'])\n"
                              "if sys.argv[1] == 'build-for-testing':\n"
                              "    sys.exit(int(os.environ.get('FAKE_BUILD_EXIT', '0')))\n"
                              "sys.exit(int(os.environ['FAKE_EXIT']))\n")
        xcodebuild.chmod(0o755)
        if tee_exit:
            tee = fake_bin / "tee"
            tee_command = '/usr/bin/tee "$@"' if tee_writes_log else "/bin/cat"
            tee.write_text(f"#!/bin/sh\n{tee_command} || exit $?\nexit {tee_exit}\n")
            tee.chmod(0o755)
        argv_file = directory / "argv.jsonl"
        log_file = directory / "unit test.log"
        env = {**os.environ, "PATH": str(fake_bin) + os.pathsep + os.environ["PATH"],
               "DUNE_SIM_TEST_LOCK_FD": "fixture", "DAILVE_IOS_DESTINATION": "platform=iOS Simulator,name=Fixture",
               "DAILVE_WATCH_DESTINATION": "platform=watchOS Simulator,name=Fixture",
               "FAKE_ARGV": str(argv_file), "FAKE_LOG": log_text, "FAKE_EXIT": str(build_exit)}
        if with_boot:
            # Exercise real boot/destination helpers against fake tools only.
            git = fake_bin / "git"
            git.write_text("#!/bin/sh\n"
                           'case "$1:$2" in\n'
                           'show:HEAD:*)\n'
                           '    path=${2#HEAD:}\n'
                           '    name=${path##*/}\n'
                           '    if [ -n "$FAKE_SCHEME_DRIFT" ]; then\n'
                           '        printf "%s\\n" "$name" >> "$FAKE_EVENTS"\n'
                           '    fi\n'
                           '    if [ "$FAKE_SCHEME_DRIFT" = "$name" ]; then\n'
                           '        printf "%s\\n" "Expected committed scheme"\n'
                           '    else\n'
                           '        cat "$path"\n'
                           '    fi\n'
                           '    exit $? ;;\n'
                           'esac\n'
                           'exit 1\n')
            git.chmod(0o755)
            xcrun = fake_bin / "xcrun"
            xcrun.write_text(f"#!{sys.executable}\n"
                              "import json, os, sys\n"
                              "from pathlib import Path\n"
                              "events = Path(os.environ['FAKE_EVENTS'])\n"
                              "command = sys.argv[2]\n"
                              "if command == 'list':\n"
                              "    if '--json' in sys.argv:\n"
                              "        runtimes = {'com.apple.CoreSimulator.SimRuntime.watchOS-27-0':'BBBB-2222',\n"
                              "                    'com.apple.CoreSimulator.SimRuntime.iOS-27-0':'AAAA-1111'}\n"
                              "        if sys.argv[3] == 'runtimes':\n"
                              "            print(json.dumps({'runtimes':[{'identifier':runtime, 'version':'27.0', 'isAvailable':True} for runtime in runtimes]}))\n"
                              "        else:\n"
                              "            state = 'Shutdown' if os.environ.get('FAKE_BAD_READY') else 'Booted'\n"
                              "            print(json.dumps({'devices':{runtime:[{'udid':udid,'state':state,'isAvailable':True}] for runtime,udid in runtimes.items()}}))\n"
                              "        sys.exit(0)\n"
                              "    if (int(os.environ['FAKE_WATCH_LOOKUP_EXIT']) and\n"
                              "            events.exists() and 'DUNETests' in events.read_text()):\n"
                              "        sys.exit(int(os.environ['FAKE_WATCH_LOOKUP_EXIT']))\n"
                              "    print('AAAA-1111 (Shutdown)\\nBBBB-2222 (Shutdown)')\n"
                              "elif command == 'boot':\n"
                              "    with events.open('a') as output:\n"
                              "        output.write('boot:' + sys.argv[3] + '\\n')\n"
                              "elif command != 'bootstatus':\n"
                              "    sys.exit(99)\n")
            xcrun.chmod(0o755)
            env.update({"DAILVE_IOS_DESTINATION": "platform=iOS Simulator,id=AAAA-1111",
                        "DAILVE_WATCH_DESTINATION": "platform=watchOS Simulator,id=BBBB-2222",
                        "FAKE_EVENTS": str(directory / "events.log"),
                        "FAKE_WATCH_LOOKUP_EXIT": str(watch_lookup_exit),
                        "SIMULATOR_BOOT_RETRIES": "0", "SIMULATOR_BOOT_TIMEOUT": "3"})
        env.update(extra_env or {})
        result = subprocess.run(["bash", str(RUNNER), "--no-regen", "--log-file", str(log_file), *args],
                                cwd=ROOT, env=env, capture_output=True, text=True, timeout=15)
        commands = [json.loads(line) for line in argv_file.read_text().splitlines()] if argv_file.exists() else []
        return result, commands

    def test_watch_build_completes_before_boot_and_native_execution(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory)
            result, commands = self.fake_run(path, "--watch-only", "--build-before-boot", with_boot=True)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertEqual(commands[0][0], "build-for-testing")
            self.assertIn("generic/platform=watchOS Simulator", commands[0])
            self.assertIn("-showdestinations", commands[1])
            self.assertEqual(commands[2][0], "test-without-building")
            self.assertEqual((path / "events.log").read_text().splitlines(),
                             ["build:DUNEWatchTests", "boot:BBBB-2222", "DUNEWatchTests"])

    def test_ios_build_completes_before_boot_and_native_execution(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory)
            result, commands = self.fake_run(
                path, "--ios-only", "--build-before-boot", with_boot=True,
                extra_env={"CI": "true"},
            )
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertEqual(commands[0][0], "build-for-testing")
            self.assertIn("generic/platform=iOS Simulator", commands[0])
            self.assertIn("ARCHS=" + os.uname().machine, commands[0])
            self.assertIn("-showdestinations", commands[1])
            self.assertEqual(commands[2][0], "test-without-building")
            self.assertEqual(option_values(commands[2], "-only-testing"), ["DUNETests"])
            self.assertEqual(option_values(commands[2], "-parallel-testing-enabled"), ["NO"])
            self.assertEqual((path / "events.log").read_text().splitlines(),
                             ["build:DUNETests", "boot:AAAA-1111", "DUNETests"])

    def test_ios_unavailable_destination_does_not_execute_tests(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            result, commands = self.fake_run(
                Path(directory), "--ios-only", "--build-before-boot", with_boot=True,
                extra_env={"FAKE_BAD_READY": "1"},
            )
            self.assertEqual(result.returncode, 2, result.stdout + result.stderr)
            self.assertEqual(commands[0][0], "build-for-testing")
            self.assertFalse(any(c[0] == "test-without-building" for c in commands))

    def test_watch_ci_checks_regenerated_schemes_before_build(self) -> None:
        for drift in ("none", "DUNEWatchTests.xcscheme"):
            with self.subTest(drift=drift), tempfile.TemporaryDirectory() as directory:
                path = Path(directory)
                result, commands = self.fake_run(
                    path, "--watch-only", "--build-before-boot", with_boot=True,
                    extra_env={"CI": "true", "FAKE_SCHEME_DRIFT": drift},
                )
                events = (path / "events.log").read_text().splitlines()
                self.assertEqual(events[:2], ["DUNEWatch.xcscheme", "DUNEWatchTests.xcscheme"])
                if drift == "none":
                    self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                    self.assertEqual(events[2:4], ["DUNEWatchUITests.xcscheme", "build:DUNEWatchTests"])
                else:
                    self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
                    self.assertIn("Regenerated Watch scheme differs from HEAD", result.stderr)
                    self.assertEqual(commands, [])
                    self.assertEqual(len(events), 2)

    def test_ios_ci_does_not_check_regenerated_watch_schemes(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory)
            result, _ = self.fake_run(
                path, "--ios-only", with_boot=True,
                extra_env={"CI": "true", "FAKE_SCHEME_DRIFT": "DUNEWatch.xcscheme"},
            )
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertEqual((path / "events.log").read_text().splitlines(), ["boot:AAAA-1111", "DUNETests"])

    def test_failed_watch_build_never_boots_or_executes_tests(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory)
            compiler_error = "CompetitionComponents.swift:83: error: incorrect argument labels in call"
            result, commands = self.fake_run(path, "--watch-only", "--build-before-boot", with_boot=True,
                                             log_text=compiler_error + "\n" + "Compiling other files\n" * 100,
                                             extra_env={"FAKE_BUILD_EXIT": "65"})
            self.assertEqual(result.returncode, 65)
            self.assertEqual(len(commands), 1)
            self.assertEqual((path / "events.log").read_text().splitlines(), ["build:DUNEWatchTests"])
            self.assertIn(compiler_error, result.stdout)

    def test_bootstatus_success_with_shutdown_readback_never_executes_tests(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory)
            result, commands = self.fake_run(path, "--watch-only", "--build-before-boot", with_boot=True,
                                             extra_env={"FAKE_BAD_READY": "1"})
            self.assertEqual(result.returncode, 2, result.stdout + result.stderr)
            self.assertEqual(commands[0][0], "build-for-testing")
            self.assertFalse(any(c[0] == "test-without-building" for c in commands))

    def test_watch_ci_suite_cannot_pass_with_zero_or_unknown_test_count(self) -> None:
        for log in ("Executed 0 tests, with 0 failures\n", "** TEST SUCCEEDED **\n"):
            with self.subTest(log=log), tempfile.TemporaryDirectory() as directory:
                result, _ = self.fake_run(Path(directory), "--watch-only", "--build-before-boot",
                                           with_boot=True, log_text=log)
                self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
                self.assertIn("no positive passing-test count", result.stdout)

    def test_explicit_ai_scheme_and_result_bundle_are_preserved(self) -> None:
        result, commands = self.dry_run("--ios-only", "--ios-scheme", "DUNEAIEvaluations",
                                        "--result-bundle-path", "/tmp/ai results.xcresult")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(option_values(commands[0], "-scheme"), ["DUNEAIEvaluations"])
        self.assertEqual(option_values(commands[0], "-resultBundlePath"), ["/tmp/ai results.xcresult"])

    def test_invalid_output_path_options_fail_before_the_simulator_lock(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory)
            python = path / "python3"
            python.write_text('#!/bin/sh\necho "fixture simulator lock reached" >&2\nexit 99\n')
            python.chmod(0o755)
            env = {**os.environ, "PATH": str(path) + os.pathsep + os.environ["PATH"],
                   "DUNE_SIM_TEST_LOCK_FD": "fixture"}
            for mode in ("--ios-only", "--watch-only"):
                for option in ("--log-file", "--result-bundle-path"):
                    for value in ((), ("",), ("-",), ("-q",), ("--no-regen",)):
                        with self.subTest(mode=mode, option=option, value=value):
                            result = subprocess.run(
                                ["bash", str(RUNNER), mode, option, *value], cwd=ROOT, env=env,
                                capture_output=True, text=True, timeout=10,
                            )
                            self.assertEqual(result.returncode, 2, result.stdout + result.stderr)
                            self.assertIn(f"{option} requires a path", result.stderr)
                            self.assertNotIn("fixture simulator lock reached", result.stderr)

    def test_output_paths_preserve_dash_names_and_spaces(self) -> None:
        for mode in ("--ios-only", "--watch-only"):
            with self.subTest(mode=mode), tempfile.TemporaryDirectory() as directory:
                path = Path(directory)
                log = path / "-unit test.log"
                bundle = "./-unit results.xcresult"
                result, commands = self.fake_run(
                    path, mode, "--stream-log", "--log-file", str(log), "--result-bundle-path", bundle,
                )
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertEqual(len(commands), 1)
                self.assertEqual(option_values(commands[0], "-resultBundlePath"), [bundle])
                self.assertIn("Executed 1 test", log.read_text())

    def test_platform_specific_options_require_a_single_matching_platform(self) -> None:
        for args in [("--build-before-boot",), ("--result-bundle-path", "x.xcresult"),
                     ("--watch-only", "--ios-scheme", "DUNEAIEvaluations"),
                     ("--ios-only", "--ios-scheme", "OtherScheme")]:
            with self.subTest(args=args):
                result, commands = self.dry_run(*args)
                self.assertEqual(result.returncode, 2)
                self.assertFalse(commands)

    def test_each_platform_boots_immediately_before_its_suite(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory)
            result, commands = self.fake_run(path, with_boot=True)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertEqual(len(commands), 2)
            self.assertEqual((path / "events.log").read_text().splitlines(),
                             ["boot:AAAA-1111", "DUNETests", "boot:BBBB-2222", "DUNEWatchTests"])

    def test_watch_preflight_failure_preserves_completed_ios_suite(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory)
            result, commands = self.fake_run(path, with_boot=True, watch_lookup_exit=17)
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            self.assertEqual([option_values(command, "-scheme") for command in commands], [["DUNETests"]])
            self.assertIn("device lookup failed", result.stdout)
            self.assertIn("exit 17", result.stdout)
            self.assertIn("Executed 1 test", (path / "unit test.log").read_text())

    def test_single_platform_does_not_boot_the_other(self) -> None:
        for mode, device, suite in (("--ios-only", "AAAA-1111", "DUNETests"),
                                    ("--watch-only", "BBBB-2222", "DUNEWatchTests")):
            with self.subTest(mode=mode), tempfile.TemporaryDirectory() as directory:
                path = Path(directory)
                result, commands = self.fake_run(path, mode, with_boot=True)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertEqual(len(commands), 1)
                self.assertEqual((path / "events.log").read_text().splitlines(), [f"boot:{device}", suite])

    def test_stream_log_reports_tee_failure_and_preserves_xcodebuild_failure(self) -> None:
        for mode, suite in (("--ios-only", "iOS unit tests"), ("--watch-only", "Watch unit tests")):
            for build_exit, expected in ((0, 74), (65, 65)):
                with self.subTest(mode=mode, build_exit=build_exit), tempfile.TemporaryDirectory() as directory:
                    path = Path(directory)
                    result, commands = self.fake_run(path, mode, "--stream-log",
                                                     build_exit=build_exit, tee_exit=74)
                    self.assertEqual(len(commands), 1)
                    self.assertIn("Executed 1 test", (path / "unit test.log").read_text())
                    self.assertEqual(result.returncode, expected, result.stdout + result.stderr)
                    self.assertIn(f"{suite}: log streaming failed (tee exit 74, xcodebuild exit {build_exit})",
                                  result.stderr)
                    self.assertNotIn(f"{suite}: passed", result.stdout)

    def test_stream_log_failure_does_not_summarize_previous_log(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory)
            previous_log = "Executed 123 tests, with 1 failure\nerror: previous run\n"
            log_file = path / "unit test.log"
            log_file.write_text(previous_log)

            result, _ = self.fake_run(path, "--watch-only", "--stream-log", build_exit=65,
                                      tee_exit=74, tee_writes_log=False)

            self.assertEqual(result.returncode, 65, result.stdout + result.stderr)
            self.assertEqual(log_file.read_text(), previous_log)
            self.assertNotIn("Last reported test count", result.stdout)
            self.assertNotIn("previous run", result.stdout + result.stderr)

    def test_stream_log_with_successful_tee_reports_pass(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory)
            result, _ = self.fake_run(path, "--watch-only", "--stream-log")
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn("Watch unit tests: passed", result.stdout)
            self.assertIn("Executed 1 test", (path / "unit test.log").read_text())

    def test_fake_execution_preserves_routing_and_split_logs(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory)
            result, commands = self.fake_run(path, "--only-testing", IOS, "--only-testing", WATCH)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertEqual([option_values(command, "-scheme") for command in commands],
                             [["DUNETests"], ["DUNEWatchTests"]])
            self.assertEqual([option_values(command, "-only-testing") for command in commands],
                             [[IOS], [WATCH]])
            self.assertTrue((path / "unit test.log").exists())
            self.assertTrue((path / "unit test-watch.log").exists())

    def test_valid_and_helper_selectors_do_not_launch(self) -> None:
        for helper in ("DUNETests/MockHRVService", "DUNETests/MockHRVService/fetchHRVSamples"):
            with self.subTest(helper=helper), tempfile.TemporaryDirectory() as directory:
                result, commands = self.fake_run(Path(directory), "--only-testing", IOS,
                                                 "--only-testing", helper)
                self.assertEqual(result.returncode, 2)
                self.assertEqual(commands, [])

    def test_mixed_valid_and_unknown_selector_does_not_launch(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            result, commands = self.fake_run(Path(directory), "--only-testing", IOS,
                                             "--only-testing", "DUNETests/UnknownSuite")
            self.assertEqual(result.returncode, 2)
            self.assertEqual(commands, [])

    def test_invalid_selector_does_not_launch_fake_xcodebuild(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            result, commands = self.fake_run(Path(directory), "--watch-only", "--only-testing", IOS)
            self.assertEqual(result.returncode, 2)
            self.assertEqual(commands, [])
            self.assertFalse((Path(directory) / "unit test.log").exists())

    def test_no_argument_invocation_reenters_lock_wrapper(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory)
            fake_bin = path / "bin"
            fake_bin.mkdir()
            argv_file = path / "argv.jsonl"
            log_file = path / "default.log"
            python = fake_bin / "python3"
            python.write_text("#!/bin/sh\n"
                              'case "$1:$3" in\n'
                              '  */simulator-test-lock.py:--)\n'
                              '    shift 3\n'
                              '    [ "$#" -eq 1 ] || exit 42\n'
                              '    DUNE_SIM_TEST_LOCK_FD=fixture exec "$1" --no-regen --log-file "$FAKE_DEFAULT_LOG" ;;\n'
                              '  */simulator-test-lock.py:--verify) exit 0 ;;\n'
                              'esac\n'
                              'case "$1" in */watch-simulator-preflight.py) echo "$2"; exit 0 ;; esac\n'
                              f'exec "{sys.executable}" "$@"\n')
            python.chmod(0o755)
            xcodegen = fake_bin / "xcodegen"
            xcodegen.write_text("#!/bin/sh\nexit 0\n")
            xcodegen.chmod(0o755)
            xcodebuild = fake_bin / "xcodebuild"
            xcodebuild.write_text(f"#!{sys.executable}\n"
                                  "import json, os, sys\n"
                                  "with open(os.environ['FAKE_ARGV'], 'a') as output:\n"
                                  "    output.write(json.dumps(sys.argv[1:]) + '\\n')\n"
                                  "print('Executed 1 test, with 0 failures')\n")
            xcodebuild.chmod(0o755)
            env = {**os.environ, "PATH": str(fake_bin) + os.pathsep + os.environ["PATH"],
                   "FAKE_ARGV": str(argv_file), "FAKE_DEFAULT_LOG": str(log_file),
                   "DAILVE_IOS_DESTINATION": "platform=iOS Simulator,name=Fixture",
                   "DAILVE_WATCH_DESTINATION": "platform=watchOS Simulator,name=Fixture"}
            result = subprocess.run(["bash", str(RUNNER)], cwd=ROOT, env=env,
                                    capture_output=True, text=True, timeout=15)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            commands = [json.loads(line) for line in argv_file.read_text().splitlines()]
            self.assertEqual([option_values(command, "-only-testing") for command in commands],
                             [["DUNETests"], ["DUNEWatchTests"]])

    def test_zero_and_missing_execution_count_fail(self) -> None:
        for log_text in ("Executed 0 tests, with 0 failures", "** TEST SUCCEEDED **",
                         "Test run with 0 tests in 1 suite passed after 0.1 seconds."):
            with self.subTest(log_text=log_text), tempfile.TemporaryDirectory() as directory:
                result, commands = self.fake_run(Path(directory), "--ios-only", "--only-testing", IOS,
                                                 log_text=log_text)
                self.assertEqual(len(commands), 1)
                self.assertEqual(result.returncode, 1)
                self.assertIn("no positive passing-test count", result.stdout)

    def test_xctest_requires_a_non_skipped_passing_test_on_each_platform(self) -> None:
        for mode, selector in (("--ios-only", IOS), ("--watch-only", WATCH)):
            for count, expected in ((1, 1), (2, 0)):
                with self.subTest(mode=mode, count=count), tempfile.TemporaryDirectory() as directory:
                    result, commands = self.fake_run(
                        Path(directory), mode, "--only-testing", selector, "--stream-log",
                        log_text=f"Executed {count} {'test' if count == 1 else 'tests'}, "
                                 "with 1 test skipped and 0 failures (0 unexpected) in 0.001 seconds.",
                    )
                    self.assertEqual(len(commands), 1)
                    self.assertEqual(result.returncode, expected, result.stdout + result.stderr)
                    self.assertIn("Last reported skips: 1", result.stdout)
                    if expected:
                        self.assertIn("no positive passing-test count", result.stdout)
                        self.assertEqual((result.stdout + result.stderr).count("Full log:"), 1)

    def test_diagnostics_and_failed_summaries_are_not_pass_evidence(self) -> None:
        for log_text in (
            "host said: Executed 1 test, with 0 failures",
            "host said: ✔ Test run with 1 test in 1 suite passed",
            "Executed 1 test, with 1 failure",
            "✘ Test run with 1 test in 1 suite failed",
        ):
            with self.subTest(log_text=log_text), tempfile.TemporaryDirectory() as directory:
                result, _ = self.fake_run(Path(directory), "--ios-only", log_text=log_text)
                self.assertEqual(result.returncode, 1)
                self.assertIn("no positive passing-test count", result.stdout)

    def test_swift_testing_summary_counts_skipped_tests_in_zero_suites(self) -> None:
        for count, expected in ((1, 1), (2, 0)):
            noun = "test" if count == 1 else "tests"
            with self.subTest(count=count), tempfile.TemporaryDirectory() as directory:
                result, _ = self.fake_run(
                    Path(directory), "--watch-only", "--only-testing", WATCH,
                    log_text="◇ Test run started.\n"
                             "➜ Test skippedFixture() skipped: \"Skip fixture\"\n"
                             f"✔ Test run with {count} {noun} in 0 suites passed after 0.001 seconds.",
                )
                self.assertEqual(result.returncode, expected, result.stdout + result.stderr)

    def test_modern_swift_testing_count_after_xctest_zero(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            result, commands = self.fake_run(
                Path(directory), "--ios-only", "--only-testing", IOS,
                log_text="Executed 0 tests, with 0 failures (0 unexpected)\n"
                         "✔ Test run with 20 tests in 1 suite passed after 0.236 seconds.")
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertEqual(len(commands), 1)
            self.assertIn("Last reported test count: 20", result.stdout)

    def test_modern_swift_testing_plural_suites(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            result, _ = self.fake_run(Path(directory), "--ios-only", "--only-testing", IOS,
                                      log_text="Test run with 21 tests in 2 suites passed after 0.3 seconds.")
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn("Last reported test count: 21", result.stdout)

    def test_swift_testing_count_and_nonzero_exit(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            result, _ = self.fake_run(Path(directory), "--ios-only", "--only-testing", IOS,
                                      log_text="Test run with 1 test passed")
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        with tempfile.TemporaryDirectory() as directory:
            result, _ = self.fake_run(Path(directory), "--ios-only", "--only-testing", IOS,
                                      build_exit=65)
            self.assertEqual(result.returncode, 65)


if __name__ == "__main__":
    unittest.main()
