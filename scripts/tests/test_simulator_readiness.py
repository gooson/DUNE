"""Reject false-positive bootstatus and Xcode's null-runtime destinations."""

import copy
import importlib.util
from pathlib import Path
import unittest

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


if __name__ == "__main__":
    unittest.main()
