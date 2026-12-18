"""Reject false-positive bootstatus and Xcode's null-runtime destinations."""

from contextlib import redirect_stderr, redirect_stdout
import copy
import errno
import importlib.util
from io import StringIO
import json
from pathlib import Path
import re
import runpy
import subprocess
import sys
import unittest
from unittest.mock import Mock, patch

SPEC = importlib.util.spec_from_file_location(
    "simulator_readiness", Path(__file__).resolve().parents[1] / "lib/verify-simulator-ready.py")
READY = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(READY)


class SimulatorReadinessTests(unittest.TestCase):
    def setUp(self):
        self.runtime = "com.apple.CoreSimulator.SimRuntime.watchOS-27-0"
        self.devices = {"devices": {self.runtime: [
            {"udid": "owned-watch", "state": "Booted", "isAvailable": True}]}}
        self.runtimes = {"runtimes": [
            {"identifier": self.runtime, "version": "27.0", "isAvailable": True}]}
        self.destination_row = (
            "{ platform:watchOS Simulator, arch:arm64, id:owned-watch, OS:27.0, name:Owned Watch }")
        self.destinations = "Available destinations:\n" + self.destination_row

    def validate(self, **changes):
        args = dict(devices=self.devices, runtimes=self.runtimes, destinations=self.destinations,
                    udid="owned-watch", platform="watchOS")
        return READY.validate(**(args | changes))

    def test_booted_device_requires_matching_xcode_os_and_architecture(self):
        self.assertEqual(self.validate()["architecture"], "arm64")

    def test_shutdown_after_successful_bootstatus_is_rejected(self):
        self.devices["devices"][self.runtime][0]["state"] = "Shutdown"
        with self.assertRaisesRegex(ValueError, "not booted"):
            self.validate()

    def test_missing_or_unavailable_runtime_is_rejected(self):
        for runtime in ([], [{"identifier": self.runtime, "version": "27.0", "isAvailable": False}]):
            with self.subTest(runtime=runtime), self.assertRaisesRegex(ValueError, "runtime is unavailable"):
                self.validate(runtimes={"runtimes": runtime})

    def test_null_or_mismatched_xcode_version_is_rejected(self):
        for version in ("(null)", "N/A", "27.2"):
            with self.subTest(version=version), self.assertRaisesRegex(ValueError, "usable"):
                self.validate(destinations=self.destinations.replace("OS:27.0", "OS:" + version))

    def test_missing_architecture_is_rejected(self):
        with self.assertRaisesRegex(ValueError, "usable"):
            self.validate(destinations=self.destinations.replace("arch:arm64, ", ""))

    def test_ineligible_destination_cannot_satisfy_readiness(self):
        with self.assertRaisesRegex(ValueError, "usable"):
            self.validate(destinations="Available destinations:\nIneligible destinations:\n" + self.destination_row)

    def test_ignores_field_like_text_in_device_name(self):
        for row in (
            "{ platform:watchOS Simulator, name:Spare id:owned-watch, arch:arm64, OS:27.0 }",
            "{ platform:watchOS Simulator, arch:arm64, id:other-watch, OS:27.0, name:Spare id:owned-watch }",
            "{ platform:watchOS Simulator, arch:arm64, id:owned-watch, OS:27.1, name:Watch OS:27.0 }",
            "{ platform:watchOS Simulator, id:owned-watch, OS:27.0, name:Watch, arch:arm64 }",
            "{ platform:iOS Simulator, arch:arm64, id:owned-watch, OS:27.0, name:platform:watchOS Simulator }",
        ):
            with self.subTest(row=row), self.assertRaisesRegex(ValueError, "usable"):
                self.validate(destinations="Available destinations:\n" + row)

    def test_accepts_compatible_section_with_punctuation_in_name(self):
        row = self.destination_row.replace("Owned Watch", "Watch, Ineligible destinations (error: note)")
        destinations = '\tDestinations compatible with the "DUNEWatchTests" scheme:\n\t\t' + row
        self.assertEqual(self.validate(destinations=destinations)["architecture"], "arm64")

    def test_ignores_incompatible_section_even_without_error_field(self):
        destinations = ('Destinations compatible with the "DUNEWatchTests" scheme:\n'
                        'Destinations incompatible with the "DUNEWatchTests" scheme:\n'
                        + self.destination_row)
        with self.assertRaisesRegex(ValueError, "usable"):
            self.validate(destinations=destinations)

    def test_rejects_explicit_error_in_destination_row(self):
        for row in (self.destination_row.replace("{ ", "{ error:Runtime unavailable, ", 1),
                    self.destination_row.replace(" }", ", error:Runtime unavailable }")):
            with self.subTest(row=row), self.assertRaisesRegex(ValueError, "usable"):
                self.validate(destinations="Available destinations:\n" + row)

    def test_accepts_error_delimiter_in_matching_core_simulator_name(self):
        name = "Watch, error: note"
        self.devices["devices"][self.runtime][0]["name"] = name
        row = self.destination_row.replace("Owned Watch", name)
        self.assertEqual(self.validate(destinations="Available destinations:\n" + row)["architecture"],
                         "arm64")

    def test_rejects_row_outside_available_section(self):
        with self.assertRaisesRegex(ValueError, "usable"):
            self.validate(destinations=self.destination_row + "\nAvailable destinations:\n")

    def test_rejects_malformed_name_field(self):
        row = self.destination_row.replace("name:Owned Watch", "name")
        with self.assertRaisesRegex(ValueError, "usable"):
            self.validate(destinations="Available destinations:\n" + row)

    def test_rejects_duplicate_structural_field(self):
        row = self.destination_row.replace("id:owned-watch", "id:other-watch, id:owned-watch")
        with self.assertRaisesRegex(ValueError, "usable"):
            self.validate(destinations="Available destinations:\n" + row)

    def test_duplicate_id_or_wrong_platform_cannot_satisfy_readiness(self):
        duplicate = copy.deepcopy(self.devices)
        duplicate["devices"][self.runtime] *= 2
        with self.assertRaisesRegex(ValueError, "exactly one"):
            self.validate(devices=duplicate)
        with self.assertRaisesRegex(ValueError, "not for iOS"):
            self.validate(platform="iOS")


class SimulatorReadinessCLITests(unittest.TestCase):
    def setUp(self):
        self.runtime = "com.apple.CoreSimulator.SimRuntime.watchOS-27-0"
        self.destinations = (
            "Available destinations:\n"
            "{ platform:watchOS Simulator, arch:arm64, id:owned-watch, OS:27.0, name:Owned Watch }")
        self.commands = [
            ["xcrun", "simctl", "list", "devices", "--json"],
            ["xcrun", "simctl", "list", "runtimes", "--json"],
            ["xcodebuild", "-showdestinations", "-project", "DUNE.xcodeproj",
             "-scheme", "DUNEWatchTests"],
        ]

    def successful_commands(self):
        return [
            Mock(stdout=json.dumps({"devices": {self.runtime: [
                {"udid": "owned-watch", "state": "Booted", "isAvailable": True}]}})),
            Mock(stdout=json.dumps({"runtimes": [
                {"identifier": self.runtime, "version": "27.0", "isAvailable": True}]})),
            Mock(stdout=self.destinations, stderr="Xcode warning"),
        ]

    def run_cli(self, responses, status):
        argv = [str(SPEC.origin), "--udid", "owned-watch", "--platform", "watchOS",
                "--project", "DUNE.xcodeproj", "--scheme", "DUNEWatchTests"]
        stdout, stderr = StringIO(), StringIO()
        with patch.object(sys, "argv", argv), patch.object(subprocess, "run", side_effect=responses) as run:
            with redirect_stdout(stdout), redirect_stderr(stderr), self.assertRaises(SystemExit) as exit:
                runpy.run_path(SPEC.origin, run_name="__main__")
        self.assertEqual(exit.exception.code, status)
        self.assertEqual([call.args[0] for call in run.call_args_list], self.commands[:len(responses)])
        self.assertTrue(all(call.kwargs["timeout"] == 30 for call in run.call_args_list))
        return stdout.getvalue(), stderr.getvalue()

    def test_reports_stderr_at_each_failed_command(self):
        for index, command in enumerate(self.commands):
            with self.subTest(command=command):
                failure = subprocess.CalledProcessError(
                    42, command, output="partial data", stderr="Tool error\nDetails from the tool\n")
                stdout, stderr = self.run_cli(self.successful_commands()[:index] + [failure], 2)
                self.assertEqual(stdout, "")
                self.assertIn(str(command), stderr)
                self.assertIn("exit status 42", stderr)
                self.assertIn("  | Tool error\n  | Details from the tool\n", stderr)
                self.assertNotIn("partial data", stderr)

    def test_explicit_destination_timeout_only_changes_xcode_probe(self):
        argv = [str(SPEC.origin), "--udid", "owned-watch", "--platform", "watchOS",
                "--project", "DUNE.xcodeproj", "--scheme", "DUNEWatchTests",
                "--destination-timeout", "120"]
        with patch.object(sys, "argv", argv), patch.object(
            subprocess, "run", side_effect=self.successful_commands()
        ) as run, redirect_stdout(StringIO()), self.assertRaises(SystemExit) as exit:
            runpy.run_path(SPEC.origin, run_name="__main__")
        self.assertEqual(exit.exception.code, 0)
        self.assertEqual([call.kwargs["timeout"] for call in run.call_args_list], [30, 30, 120])

    def test_remote_readback_retries_once_after_core_simulator_timeout(self):
        argv = [str(SPEC.origin), "--udid", "owned-watch", "--platform", "watchOS",
                "--project", "DUNE.xcodeproj", "--scheme", "DUNEWatchTests",
                "--simctl-timeout", "120", "--destination-timeout", "120", "--retry-once"]
        timeout = subprocess.TimeoutExpired(self.commands[0], 120)
        responses = [timeout] + self.successful_commands()
        stdout = StringIO()
        with patch.object(sys, "argv", argv), patch.object(
            subprocess, "run", side_effect=responses
        ) as run, patch("time.sleep") as sleep, redirect_stdout(stdout), redirect_stderr(
            StringIO()
        ), self.assertRaises(SystemExit) as exit:
            runpy.run_path(SPEC.origin, run_name="__main__")
        self.assertEqual(exit.exception.code, 0)
        self.assertIn("Simulator readiness:", stdout.getvalue())
        self.assertEqual([call.args[0] for call in run.call_args_list], [self.commands[0]] + self.commands)
        self.assertTrue(all(call.kwargs["timeout"] == 120 for call in run.call_args_list))
        sleep.assert_called_once_with(5)

    def test_remote_readback_fails_after_second_timeout(self):
        argv = [str(SPEC.origin), "--udid", "owned-watch", "--platform", "watchOS",
                "--project", "DUNE.xcodeproj", "--scheme", "DUNEWatchTests",
                "--simctl-timeout", "120", "--retry-once"]
        timeout = subprocess.TimeoutExpired(self.commands[0], 120)
        with patch.object(sys, "argv", argv), patch.object(
            subprocess, "run", side_effect=[timeout, timeout]
        ) as run, patch("time.sleep") as sleep, redirect_stdout(StringIO()), redirect_stderr(
            StringIO()
        ), self.assertRaises(SystemExit) as exit:
            runpy.run_path(SPEC.origin, run_name="__main__")
        self.assertEqual(exit.exception.code, 2)
        self.assertEqual(run.call_count, 2)
        sleep.assert_called_once_with(5)

    def test_prefers_bounded_tail_of_long_stderr(self):
        failure = subprocess.CalledProcessError(
            1, self.commands[0], stderr="omitted start" + "x" * 3000 + "\nConnection refused")
        _, stderr = self.run_cli([failure], 2)
        self.assertIn("  | …", stderr)
        self.assertIn("  | Connection refused", stderr)
        self.assertNotIn("omitted start", stderr)
        self.assertLess(len(stderr), 2300)

    def test_escapes_terminal_controls_in_stderr(self):
        failure = subprocess.CalledProcessError(
            1, self.commands[0], stderr="Before\r\x1b[2KError\x08\x9b0m")
        _, stderr = self.run_cli([failure], 2)
        self.assertIn("  | Before\n  | \\x1b[2KError\\x08\\x9b0m\n", stderr)
        self.assertIsNone(re.search(r"[\x08\x1b\x9b]", stderr))

    def test_reports_timeout_with_partial_non_utf8_stderr(self):
        failure = subprocess.TimeoutExpired(
            self.commands[0], 30, stderr=b"Service still starting\nPartial: \xff")
        stdout, stderr = self.run_cli([failure], 2)
        self.assertEqual(stdout, "")
        self.assertIn("timed out after 30 seconds", stderr)
        self.assertIn("  | Service still starting\n  | Partial: �", stderr)

    def test_reports_command_failure_without_stderr(self):
        _, stderr = self.run_cli([subprocess.CalledProcessError(1, self.commands[0])], 2)
        self.assertIn("exit status 1", stderr)
        self.assertEqual(len(stderr.splitlines()), 1)

    def test_reports_missing_executable_without_traceback(self):
        _, stderr = self.run_cli([FileNotFoundError(errno.ENOENT, "No such file or directory", "xcrun")], 2)
        self.assertTrue(stderr.startswith("Simulator readiness failed: "))
        self.assertIn("No such file or directory: 'xcrun'", stderr)
        self.assertNotIn("Traceback", stderr)

    def test_reports_invalid_simctl_json_structure(self):
        cases = (
            (0, [], "simctl devices response must be an object"),
            (0, {}, "simctl devices field devices must be an object"),
            (0, {"devices": None}, "simctl devices field devices must be an object"),
            (0, {"devices": {self.runtime: {}}}, "simctl devices runtime entries must be an array"),
            (0, {"devices": {self.runtime: [None]}}, "simctl devices runtime entries[0] must be an object"),
            (1, None, "simctl runtimes response must be an object"),
            (1, {}, "simctl runtimes field runtimes must be an array"),
            (1, {"runtimes": {}}, "simctl runtimes field runtimes must be an array"),
            (1, {"runtimes": [None]}, "simctl runtimes field runtimes[0] must be an object"),
        )
        for index, payload, message in cases:
            with self.subTest(payload=payload, message=message):
                responses = self.successful_commands()
                responses[index].stdout = json.dumps(payload)
                stdout, stderr = self.run_cli(responses, 2)
                self.assertEqual(stdout, "")
                self.assertEqual(stderr, f"Simulator readiness failed: {message}\n")

    def test_success_emits_only_readiness_json(self):
        stdout, stderr = self.run_cli(self.successful_commands(), 0)
        self.assertEqual(stderr, "")
        self.assertTrue(stdout.startswith("Simulator readiness: "))
        result = json.loads(stdout.removeprefix("Simulator readiness: "))
        self.assertEqual(result, {"udid": "owned-watch", "runtime": self.runtime,
                                  "version": "27.0", "state": "Booted", "architecture": "arm64"})


if __name__ == "__main__":
    unittest.main()
