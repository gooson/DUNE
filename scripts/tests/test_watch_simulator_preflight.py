"""Watch preflight fixture and runner-order tests; no simulator is launched."""
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[2]
HELPER = ROOT / 'scripts/lib/watch-simulator-preflight.py'
spec = importlib.util.spec_from_file_location('preflight', HELPER)
preflight = importlib.util.module_from_spec(spec)
spec.loader.exec_module(preflight)
ID = 'AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE'
DEST = 'platform=watchOS Simulator,id=' + ID
LATEST_RUNTIME = 'com.apple.CoreSimulator.SimRuntime.watchOS-27-10'
RUNTIME = 'com.apple.CoreSimulator.SimRuntime.watchOS-27-0'
NEW_RUNTIME = 'com.apple.CoreSimulator.SimRuntime.watchOS-27-2'
OLD_RUNTIME = 'com.apple.CoreSimulator.SimRuntime.watchOS-26-2'
ARTIFACT_NAME = 'Apple Watch Series 12 (46mm)'
ARTIFACT_OLD_ID = 'CD8A490F-5B2C-485E-8F11-CD8596FA4AAE'
ARTIFACT_NEW_ID = 'BB504ECE-7BB3-43DB-A862-11699B1BC8B5'
LATEST_DEST = f'platform=watchOS Simulator,name={ARTIFACT_NAME},OS=latest'


class PreflightTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.devices = {'devices': {RUNTIME: [{'udid': ID, 'name': 'Watch', 'isAvailable': True}]}}
        self.runtimes = {'runtimes': [{'identifier': RUNTIME, 'version': '27.0', 'isAvailable': True, 'bundlePath': self.temp.name}]}

    def test_valid_id_and_name(self):
        for dest in (DEST, 'platform=watchOS Simulator,name=Watch,OS=27.0'):
            self.assertEqual(preflight.validate(dest, self.devices, self.runtimes), DEST)

    def test_explicit_id_does_not_parse_fixed_version(self):
        with mock.patch.object(preflight, 'parse_version') as parse_version:
            self.assertEqual(preflight.validate(DEST + ',OS=27.0.0', self.devices, self.runtimes), DEST)
            parse_version.assert_not_called()

    def test_invalid_ids_and_unknown_device(self):
        for value in ('', 'oops', ID.replace('A', 'B')):
            with self.subTest(value=value), self.assertRaises(ValueError):
                preflight.validate('platform=watchOS Simulator,id=' + value, self.devices, self.runtimes)

    def test_missing_and_unavailable_runtime(self):
        with self.assertRaisesRegex(ValueError, 'runtime is missing'):
            preflight.validate(DEST, self.devices, {'runtimes': []})
        self.runtimes['runtimes'][0]['isAvailable'] = False
        with self.assertRaisesRegex(ValueError, 'runtime is missing'):
            preflight.validate(DEST, self.devices, self.runtimes)

    def test_missing_bundle(self):
        self.runtimes['runtimes'][0]['bundlePath'] += '/missing'
        with self.assertRaisesRegex(ValueError, 'bundle is missing'):
            preflight.validate(DEST, self.devices, self.runtimes)

    def test_unavailable_device(self):
        self.devices['devices'][RUNTIME][0]['isAvailable'] = False
        with self.assertRaisesRegex(ValueError, 'simulator is unavailable'):
            preflight.validate(DEST, self.devices, self.runtimes)

    def test_query_failure_and_timeout_are_not_retried(self):
        for error in (subprocess.CalledProcessError(1, 'simctl'), subprocess.TimeoutExpired('simctl', 30)):
            with mock.patch.object(preflight.subprocess, 'run', side_effect=error) as run, mock.patch('sys.argv', ['helper', DEST]):
                self.assertEqual(preflight.main(), 1)
                self.assertEqual(run.call_count, 1)

    def test_cli_with_mock_simctl(self):
        bindir = Path(self.temp.name) / 'bin'
        bindir.mkdir()
        fake = bindir / 'xcrun'
        fake.write_text('#!/usr/bin/env python3\nimport os,sys\nprint(os.environ["DEVICES" if sys.argv[3] == "devices" else "RUNTIMES"])\n')
        fake.chmod(0o755)
        for missing in (False, True):
            result = subprocess.run([sys.executable, str(HELPER), DEST], capture_output=True, text=True,
                env={**os.environ, 'PATH': str(bindir) + ':' + os.environ['PATH'],
                     'DEVICES': json.dumps(self.devices), 'RUNTIMES': json.dumps({'runtimes': []} if missing else self.runtimes)})
            self.assertEqual(result.returncode, int(missing), result.stderr)
            self.assertEqual(result.stdout.strip(), '' if missing else DEST)

    def select_fixture(self):
        # Mirrors the device availability in Actions run 44808746479:
        # an unavailable 27.0 source and a same-name usable 27.2 source.
        devices = {'devices': {
            RUNTIME: [{'udid': ARTIFACT_OLD_ID, 'name': ARTIFACT_NAME, 'isAvailable': False}],
            NEW_RUNTIME: [{'udid': ARTIFACT_NEW_ID, 'name': ARTIFACT_NAME, 'isAvailable': True}],
        }}
        runtimes = {'runtimes': [
            {'identifier': RUNTIME, 'version': '27.0', 'isAvailable': False,
             'bundlePath': self.temp.name},
            {'identifier': NEW_RUNTIME, 'version': '27.2', 'isAvailable': True,
             'bundlePath': self.temp.name},
        ]}
        return devices, runtimes

    def simctl_env(self, devices, runtimes, devices_json=None, runtimes_json=None):
        bindir = Path(self.temp.name) / 'select-bin'
        bindir.mkdir(exist_ok=True)
        fake = bindir / 'xcrun'
        fake.write_text('''#!/usr/bin/env python3
import os, sys
print(os.environ['DEVICES_JSON' if sys.argv[3] == 'devices' else 'RUNTIMES_JSON'])
''')
        fake.chmod(0o755)
        return {**os.environ, 'PATH': str(bindir) + os.pathsep + str(Path(sys.executable).parent)
                + os.pathsep + os.environ['PATH'],
                'DEVICES_JSON': devices_json if devices_json is not None else json.dumps(devices),
                'RUNTIMES_JSON': runtimes_json if runtimes_json is not None else json.dumps(runtimes)}

    def run_preflight_cli(self, *arguments, devices=None, runtimes=None, devices_json=None,
                          runtimes_json=None):
        return subprocess.run([sys.executable, str(HELPER), *arguments],
                              capture_output=True, text=True, timeout=10,
                              env=self.simctl_env(devices, runtimes, devices_json, runtimes_json))

    def test_select_uses_available_27_2_when_same_name_27_0_is_unavailable(self):
        devices, runtimes = self.select_fixture()
        result = self.run_preflight_cli('--select', ARTIFACT_NAME, 'latest',
                                     devices=devices, runtimes=runtimes)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.strip(), 'platform=watchOS Simulator,id=' + ARTIFACT_NEW_ID)

    def test_explicit_latest_prefers_highest_usable_numeric_version(self):
        devices, runtimes = self.select_fixture()
        devices['devices'][LATEST_RUNTIME] = [{'udid': ID, 'name': ARTIFACT_NAME, 'isAvailable': True}]
        latest = {'identifier': LATEST_RUNTIME, 'version': '27.10', 'isAvailable': True,
                  'bundlePath': self.temp.name}
        runtimes['runtimes'].append(latest)

        self.assertEqual(preflight.validate(LATEST_DEST, devices, runtimes), DEST)

        latest['bundlePath'] = str(Path(self.temp.name) / 'missing')
        self.assertEqual(preflight.validate(LATEST_DEST, devices, runtimes),
                         f'platform=watchOS Simulator,id={ARTIFACT_NEW_ID}')

    def test_explicit_latest_rejects_ambiguous_devices_on_the_latest_runtime(self):
        devices, runtimes = self.select_fixture()
        devices['devices'][NEW_RUNTIME].append({'udid': ID, 'name': ARTIFACT_NAME, 'isAvailable': True})
        result = self.run_preflight_cli(LATEST_DEST, devices=devices, runtimes=runtimes)

        self.assertEqual(result.returncode, 1)
        self.assertEqual(result.stdout, '')
        self.assertIn('Specify a device ID', result.stderr)
        self.assertEqual(preflight.validate(DEST, devices, runtimes), DEST)

    def test_explicit_latest_treats_equivalent_numeric_runtime_versions_as_ambiguous(self):
        devices, runtimes = self.select_fixture()
        equivalent_runtime = NEW_RUNTIME + '-0'
        devices['devices'][equivalent_runtime] = [{'udid': ID, 'name': ARTIFACT_NAME, 'isAvailable': True}]
        runtimes['runtimes'].append({'identifier': equivalent_runtime, 'version': '27.2.0', 'isAvailable': True,
                                     'bundlePath': self.temp.name})

        with self.assertRaisesRegex(ValueError, 'Specify a device ID'):
            preflight.validate(LATEST_DEST, devices, runtimes)

    def test_explicit_latest_requires_an_available_watch_with_the_requested_name(self):
        devices, runtimes = self.select_fixture()
        devices['devices'][NEW_RUNTIME][0]['name'] = 'Different Watch'
        with self.assertRaisesRegex(ValueError, 'no available Watch simulator matches the requested name'):
            preflight.validate(LATEST_DEST, devices, runtimes)
        with self.assertRaisesRegex(ValueError, 'OS=latest requires a Watch simulator name'):
            preflight.validate('platform=watchOS Simulator,OS=latest', devices, runtimes)

    def test_watch_runner_resolves_explicit_latest_and_checks_clone_compatibility(self):
        source = (ROOT / 'scripts/test-unit.sh').read_text()
        block = source[source.rindex('if [[ "$RUN_WATCH" -eq 1 ]]'):]
        shell = '''set -euo pipefail
RUN_WATCH=1; DRY_RUN=0; ROOT_DIR="$WATCH_TEST_ROOT"; ONLY_TESTING=(); WATCH_ONLY_TESTING=()
WATCH_SIM_NAME=Watch; WATCH_SIM_OS=27.0; WATCH_SCHEME=Test; WATCH_LOG_FILE=log
DAILVE_WATCH_DESTINATION="$1"; WATCH_DESTINATION="$1"; BUILD_BEFORE_BOOT=0
apply_worktree_destination() { echo "clone:$1" >&2; echo "$WATCH_TEST_CLONE_DEST"; }
preboot_from_destination() { echo "boot:$1" >&2; }
run_suite() { echo "suite:$3" >&2; }
''' + block
        watch_type = 'com.apple.CoreSimulator.SimDeviceType.Apple-Watch-Series-12-46mm'
        incompatible = 'worktree Watch differs from the selected source runtime or device type'
        cases = (
            (NEW_RUNTIME, watch_type, True, None),
            (NEW_RUNTIME, watch_type, False, 'selected Watch simulator is unavailable'),
            (RUNTIME, watch_type, True, incompatible),
            (NEW_RUNTIME, 'com.apple.CoreSimulator.SimDeviceType.Apple-Watch-SE-3-44mm', True, incompatible),
        )
        for clone_runtime, clone_type, clone_available, error in cases:
            with self.subTest(runtime=clone_runtime, device_type=clone_type, available=clone_available):
                devices, runtimes = self.select_fixture()
                devices['devices'][NEW_RUNTIME][0]['deviceTypeIdentifier'] = watch_type
                if clone_runtime == RUNTIME:
                    runtimes['runtimes'][0]['isAvailable'] = True
                devices['devices'][clone_runtime].append({
                    'udid': ID, 'name': 'Watch-wt-fixture', 'isAvailable': clone_available,
                    'deviceTypeIdentifier': clone_type,
                })
                env = {**self.simctl_env(devices, runtimes), 'WATCH_TEST_ROOT': str(ROOT),
                       'WATCH_TEST_CLONE_DEST': DEST}
                result = subprocess.run(['bash', '-c', shell, 'test', LATEST_DEST],
                                        capture_output=True, text=True, env=env, timeout=10)
                self.assertEqual(result.returncode, int(error is not None), result.stderr)
                trace = result.stderr.splitlines()
                self.assertEqual(trace[0], f'clone:platform=watchOS Simulator,id={ARTIFACT_NEW_ID}')
                if error is None:
                    self.assertEqual(trace[1:], [f'boot:{DEST}', f'suite:{DEST}'])
                else:
                    self.assertEqual(len(trace), 2)
                    self.assertIn(error, trace[1])

    def test_matching_source_accepts_the_original_simulator_outside_a_worktree(self):
        result = self.run_preflight_cli(DEST, '--match-source', ID.lower(),
                                       devices=self.devices, runtimes=self.runtimes)

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.strip(), DEST)

    def test_explicit_unavailable_27_0_never_falls_forward(self):
        devices, runtimes = self.select_fixture()
        for arguments in (
            ('platform=watchOS Simulator,id=' + ARTIFACT_OLD_ID,),
            ('platform=watchOS Simulator,name=' + ARTIFACT_NAME + ',OS=27.0',),
        ):
            with self.subTest(arguments=arguments):
                result = self.run_preflight_cli(*arguments, devices=devices, runtimes=runtimes)
                self.assertNotEqual(result.returncode, 0)
                self.assertEqual(result.stdout.strip(), '')

        default_select = self.run_preflight_cli('--select', ARTIFACT_NAME, '27.0',
                                             devices=devices, runtimes=runtimes)
        self.assertEqual(default_select.returncode, 0, default_select.stderr)
        self.assertEqual(default_select.stdout.strip(),
                         'platform=watchOS Simulator,id=' + ARTIFACT_NEW_ID)

    def test_available_device_needs_an_installed_runtime_and_requested_version_wins(self):
        devices, runtimes = self.select_fixture()
        devices['devices'][RUNTIME][0]['isAvailable'] = True
        self.assertEqual(preflight.select(ARTIFACT_NAME, '27.0', devices, runtimes),
                         f'platform=watchOS Simulator,id={ARTIFACT_NEW_ID}')
        runtimes['runtimes'][0]['isAvailable'] = True
        self.assertEqual(preflight.select(ARTIFACT_NAME, '27.0', devices, runtimes),
                         f'platform=watchOS Simulator,id={ARTIFACT_OLD_ID}')

    def test_equivalent_numeric_version_selects_requested_runtime_in_both_cli_modes(self):
        devices, runtimes = self.select_fixture()
        devices['devices'][RUNTIME][0]['isAvailable'] = True
        runtimes['runtimes'][0]['isAvailable'] = True
        for stored, requested in (('27.0', '27.0.0'), ('27.0.0', '27.0')):
            runtimes['runtimes'][0]['version'] = stored
            for arguments in (
                ('--select', ARTIFACT_NAME, requested),
                (f'platform=watchOS Simulator,name={ARTIFACT_NAME},OS={requested}',),
            ):
                with self.subTest(stored=stored, arguments=arguments):
                    result = self.run_preflight_cli(*arguments, devices=devices, runtimes=runtimes)
                    self.assertEqual(result.returncode, 0, result.stderr)
                    self.assertEqual(result.stdout.strip(),
                                     f'platform=watchOS Simulator,id={ARTIFACT_OLD_ID}')

    def test_fixed_version_rejects_distinct_patch_and_equivalent_duplicate(self):
        devices, runtimes = self.select_fixture()
        devices['devices'][RUNTIME][0]['isAvailable'] = True
        runtimes['runtimes'][0]['isAvailable'] = True
        destination = f'platform=watchOS Simulator,name={ARTIFACT_NAME}'
        with self.assertRaisesRegex(ValueError, 'exactly one'):
            preflight.validate(destination + ',OS=27.0.1', devices, runtimes)

        runtimes['runtimes'][1]['version'] = '27.0.0'
        runtimes['runtimes'][1]['isAvailable'] = True
        with self.assertRaisesRegex(ValueError, 'exactly one'):
            preflight.validate(destination + ',OS=27.0', devices, runtimes)

    def test_select_fails_when_no_valid_clone_or_compatible_runtime(self):
        devices, runtimes = self.select_fixture()
        fixtures = [
            ({'devices': {NEW_RUNTIME: []}}, runtimes),
            ({'devices': {RUNTIME: devices['devices'][RUNTIME]}}, runtimes),
            (devices, {'runtimes': [dict(runtimes['runtimes'][0]),
                                    {**runtimes['runtimes'][1], 'isAvailable': False}]}),
            ({'devices': {OLD_RUNTIME: [{'udid': ARTIFACT_NEW_ID,
                                        'name': ARTIFACT_NAME, 'isAvailable': True}]}},
             {'runtimes': [{'identifier': OLD_RUNTIME, 'version': '26.2',
                            'isAvailable': True, 'bundlePath': self.temp.name}]}),
        ]
        for candidate_devices, candidate_runtimes in fixtures:
            with self.subTest(devices=candidate_devices, runtimes=candidate_runtimes):
                result = self.run_preflight_cli('--select', ARTIFACT_NAME, 'latest',
                                             devices=candidate_devices, runtimes=candidate_runtimes)
                self.assertNotEqual(result.returncode, 0)
                self.assertEqual(result.stdout.strip(), '')

    def test_duplicate_watch_runtime_stops_destination_resolution_in_either_order(self):
        available = self.runtimes['runtimes'][0]
        unavailable = dict(available, isAvailable=False)
        for entries in ([available, unavailable], [unavailable, available]):
            for arguments in (('--select', 'Watch', '27.0'), (DEST,),
                              ('platform=watchOS Simulator,name=Watch,OS=latest',),
                              (DEST, '--match-source', ID)):
                with self.subTest(entries=entries, arguments=arguments):
                    result = self.run_preflight_cli(*arguments, devices=self.devices,
                                                    runtimes={'runtimes': entries})
                    self.assertEqual(result.returncode, 1)
                    self.assertEqual(result.stdout, '')
                    self.assertIn('duplicate Watch runtime identifier', result.stderr)

    def test_unrelated_runtime_duplicates_do_not_block_watch(self):
        ios = {'identifier': 'com.apple.CoreSimulator.SimRuntime.iOS-27-0'}
        self.runtimes['runtimes'].extend([ios, ios])
        self.assertEqual(preflight.validate(DEST, self.devices, self.runtimes), DEST)
        self.assertEqual(preflight.select('Watch', '27.0', self.devices, self.runtimes), DEST)

    def test_select_rejects_broken_simctl_json(self):
        devices, runtimes = self.select_fixture()
        for bad_devices, bad_runtimes in (('{', json.dumps(runtimes)),
                                          (json.dumps(devices), '{')):
            with self.subTest(bad_devices=bad_devices, bad_runtimes=bad_runtimes):
                result = self.run_preflight_cli('--select', ARTIFACT_NAME, 'latest',
                                             devices_json=bad_devices, runtimes_json=bad_runtimes)
                self.assertNotEqual(result.returncode, 0)
                self.assertEqual(result.stdout.strip(), '')

    def test_watch_runner_stops_before_clone_or_boot_and_preserves_success(self):
        source = (ROOT / 'scripts/test-unit.sh').read_text()
        block = source[source.rindex('if [[ "$RUN_WATCH" -eq 1 ]]'):]
        for fail_at, build_first, expected in ((1, False, ''), (2, False, 'clone\n'),
                                               (0, False, 'clone\nboot\nsuite\n'),
                                               (0, True, 'clone\nsuite\n')):
            with self.subTest(fail_at=fail_at, build_first=build_first):
                bindir = Path(self.temp.name) / f'case-{fail_at}-{build_first}'
                bindir.mkdir()
                script = bindir / 'python3'
                script.write_text('''#!/bin/bash
count=0
[[ ! -f "$TRACE.count" ]] || count=$(cat "$TRACE.count")
count=$((count + 1))
echo "$count" > "$TRACE.count"
if [[ "$count" -eq "$FAIL_AT" ]]; then echo "preflight failure" >&2; exit 1; fi
echo "$2"
''')
                script.chmod(0o755)
                trace = bindir / 'trace'
                shell = '''set -euo pipefail
RUN_WATCH=1; DRY_RUN=0; ROOT_DIR=.; ONLY_TESTING=(); WATCH_ONLY_TESTING=()
WATCH_SIM_NAME=Watch; WATCH_SIM_OS=27.0; WATCH_SCHEME=Test; WATCH_LOG_FILE=log
DAILVE_WATCH_DESTINATION="$1"; WATCH_DESTINATION="$1"
BUILD_BEFORE_BOOT="$BUILD_FIRST"
apply_worktree_destination() { echo clone >> "$TRACE"; echo "$1"; }
preboot_from_destination() { echo boot >> "$TRACE"; }
run_suite() { echo suite >> "$TRACE"; }
''' + block
                result = subprocess.run(['bash', '-c', shell, 'test', DEST], capture_output=True, text=True,
                                        env={**os.environ, 'PATH': str(bindir) + ':' + os.environ['PATH'],
                                             'TRACE': str(trace), 'FAIL_AT': str(fail_at), 'BUILD_FIRST': str(int(build_first))}, timeout=10)
                self.assertEqual(result.returncode, 1 if fail_at else 0, result.stderr)
                self.assertEqual(trace.read_text() if trace.exists() else '', expected)

    def test_default_watch_runner_selects_source_and_revalidates_clone(self):
        source = (ROOT / 'scripts/test-unit.sh').read_text()
        block = source[source.rindex('if [[ "$RUN_WATCH" -eq 1 ]]'):]
        bindir = Path(self.temp.name) / 'default-runner-bin'
        bindir.mkdir()
        fake_python = bindir / 'python3'
        fake_python.write_text('''#!/bin/bash
if [[ "$2" == "--select" ]]; then echo select >> "$TRACE"; else echo validate >> "$TRACE"; fi
echo "$EXPECTED_DEST"
''')
        fake_python.chmod(0o755)
        trace = bindir / 'trace'
        shell = '''set -euo pipefail
RUN_WATCH=1; DRY_RUN=0; ROOT_DIR=.; ONLY_TESTING=(); WATCH_ONLY_TESTING=()
WATCH_SIM_NAME='Apple Watch Series 12 (46mm)'; WATCH_SIM_OS=27.0; WATCH_SCHEME=Test; WATCH_LOG_FILE=log
DAILVE_WATCH_DESTINATION=''; WATCH_DESTINATION=''; BUILD_BEFORE_BOOT=0
apply_worktree_destination() { echo clone >> "$TRACE"; echo "$1"; }
preboot_from_destination() { echo boot >> "$TRACE"; }
run_suite() { echo suite >> "$TRACE"; }
''' + block
        result = subprocess.run(['bash', '-c', shell], capture_output=True, text=True,
                                env={**os.environ, 'PATH': str(bindir) + ':' + os.environ['PATH'],
                                     'TRACE': str(trace), 'EXPECTED_DEST': DEST}, timeout=10)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(trace.read_text().splitlines(),
                         ['select', 'clone', 'validate', 'boot', 'suite'])


if __name__ == '__main__':
    unittest.main()
