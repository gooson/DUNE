"""Exercise boot deadlines with a fake simctl; no simulator services are used."""

from pathlib import Path
import os
import subprocess
import tempfile
import time
import unittest


ROOT = Path(__file__).resolve().parents[2]
HELPER = ROOT / "scripts/lib/simulator-boot.sh"


class SimulatorBootTests(unittest.TestCase):
    def run_with_large_device_list(
        self, device_id: str = "fixture-device", query_exit: int = 0
    ) -> subprocess.CompletedProcess[str]:
        with tempfile.TemporaryDirectory() as directory:
            fake = Path(directory) / "xcrun"
            fake.write_text(
                "#!/usr/bin/env python3\n"
                "import os, sys\n"
                "command = sys.argv[2]\n"
                "if command == 'list' and sys.argv[3] == 'devices':\n"
                f"    print({device_id!r} + ' (Booted)', flush=True)\n"
                "    for _ in range(32):\n"
                "        os.write(1, b'other-device (Shutdown)\\n' * 4096)\n"
                "    status = int(os.environ['QUERY_EXIT'])\n"
                "    if status:\n"
                "        print('fixture lookup failure', file=sys.stderr)\n"
                "    sys.exit(status)\n"
                "elif command == 'bootstatus':\n"
                "    sys.exit(0)\n"
            )
            fake.chmod(0o755)
            return subprocess.run(
                ["bash", "-c", 'set -euo pipefail; source "$1"; wait_for_simulator_boot fixture-device fixture',
                 "boot-test", str(HELPER)],
                env={**os.environ, "ROOT_DIR": str(ROOT),
                     "QUERY_EXIT": str(query_exit),
                     "SIMULATOR_BOOT_TIMEOUT": "3", "SIMULATOR_BOOT_RETRIES": "0",
                     "PATH": directory + os.pathsep + os.environ["PATH"]},
                capture_output=True, text=True, timeout=10,
            )

    def test_present_device_is_not_rejected_when_listing_exceeds_pipe_buffer(self) -> None:
        result = self.run_with_large_device_list()
        self.assertEqual(result.returncode, 0, result.stdout[:800] + result.stderr[-800:])
        self.assertIn("bootstatus confirmed", result.stdout)

    def test_missing_device_is_still_rejected_for_large_listing(self) -> None:
        result = self.run_with_large_device_list(device_id="other-device")
        self.assertEqual(result.returncode, 1, result.stderr[-800:])
        self.assertIn("not found in device list", result.stdout)
        self.assertNotIn("bootstatus confirmed", result.stdout)

    def test_query_failure_is_not_reported_as_missing_device(self) -> None:
        for status in (17, 124):
            with self.subTest(status=status):
                result = self.run_with_large_device_list(query_exit=status)
                self.assertEqual(result.returncode, 1, result.stderr[-800:])
                self.assertIn("device lookup failed", result.stdout)
                self.assertIn(f"exit {status}", result.stdout)
                self.assertIn("fixture lookup failure", result.stderr)
                self.assertNotIn("not found in device list", result.stdout)
                self.assertNotIn("bootstatus confirmed", result.stdout)

    def run_boot_cycle(
        self, *, boot_status: int = 0, boot_output: str = "", bootstatus: int = 7,
        list_status: int = 0, device_state: str = "Shutdown",
        malformed: bool = False,
    ) -> subprocess.CompletedProcess[str]:
        with tempfile.TemporaryDirectory() as directory:
            fake = Path(directory) / "xcrun"
            fake.write_text(
                "#!/usr/bin/env python3\n"
                "import json, sys\n"
                "command = sys.argv[2]\n"
                "if command == 'boot':\n"
                f"    print({boot_output!r}, file=sys.stderr)\n"
                f"    sys.exit({boot_status})\n"
                "if command == 'bootstatus':\n"
                f"    sys.exit({bootstatus})\n"
                "if command == 'list' and sys.argv[3] == 'devices':\n"
                "    if '-j' in sys.argv:\n"
                "        devices = {'devices': {'fixture-runtime': [\n"
                "            {'udid': 'fixture-device-other', 'state': 'Booted'},\n"
                f"            {{'udid': 'fixture-device', 'state': {device_state!r}}},\n"
                "        ]}}\n"
                f"        print('invalid JSON' if {malformed!r} else json.dumps(devices))\n"
                "    else:\n"
                "        print('Other (fixture-device-other) (Booted)')\n"
                f"        print('Booted label (fixture-device) ({device_state})')\n"
                f"    sys.exit({list_status})\n"
                "sys.exit(99)\n"
            )
            fake.chmod(0o755)
            return subprocess.run(
                ["bash", "-c", 'set -euo pipefail; source "$1"; sleep() { :; }; '
                 '_try_boot_cycle fixture-device fixture 1',
                 "boot-test", str(HELPER)],
                env={**os.environ, "ROOT_DIR": str(ROOT),
                     "PATH": directory + os.pathsep + os.environ["PATH"]},
                capture_output=True, text=True, timeout=10,
            )

    def test_boot_error_text_cannot_confirm_readiness(self) -> None:
        result = self.run_boot_cycle(boot_status=1, boot_output="could not reach Booted state")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("could not reach Booted state", result.stdout)
        self.assertNotIn("simulator already booted", result.stdout)

    def test_already_booted_request_still_checks_bootstatus(self) -> None:
        result = self.run_boot_cycle(
            boot_status=1, boot_output="Unable to boot device in current state: Booted", bootstatus=0,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("bootstatus confirmed", result.stdout)

    def test_fallback_requires_successful_readback_for_exact_device(self) -> None:
        for options in ({}, {"device_state": "Booted", "list_status": 17},
                        {"device_state": "Booted", "malformed": True}):
            with self.subTest(options=options):
                result = self.run_boot_cycle(**options)
                self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        result = self.run_boot_cycle(device_state="Booted")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("simulator booted (0s)", result.stdout)

    def test_stalled_bootstatus_cannot_restart_the_attempt_budget(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            fake = Path(directory) / "xcrun"
            fake.write_text("#!/bin/sh\ncase \"$2\" in\n"
                            "boot) exit 0 ;;\nbootstatus) exec sleep 20 ;;\n"
                            "list) echo 'fixture-device (Booted)' ;;\nesac\n")
            fake.chmod(0o755)
            started = time.monotonic()
            result = subprocess.run(
                ["bash", "-c", 'source "$1"; _try_boot fixture-device fixture 1',
                 "boot-test", str(HELPER)],
                env={**os.environ, "ROOT_DIR": str(ROOT),
                     "PATH": directory + os.pathsep + os.environ["PATH"]},
                capture_output=True, text=True, timeout=10,
            )
            self.assertEqual(result.returncode, 124, result.stderr)
            self.assertLess(time.monotonic() - started, 8)
            self.assertNotIn("simulator booted", result.stdout)


if __name__ == "__main__":
    unittest.main()
