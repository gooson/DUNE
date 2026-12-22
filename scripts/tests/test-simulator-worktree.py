#!/usr/bin/env python3
"""Check simulator isolation without booting or deleting any simulator."""

import contextlib
import importlib.util
import io
import json
import os
import pathlib
import shutil
import subprocess
import tempfile
import threading
import time
import unittest
from concurrent.futures import ThreadPoolExecutor
from unittest import mock


SCRIPT = pathlib.Path(__file__).resolve().parents[1] / "lib/simulator-worktree.sh"
REGISTRY_SCRIPT = pathlib.Path(__file__).resolve().parents[1] / "lib/worktree-simulator-registry.py"
DEADLINE_SCRIPT = pathlib.Path(__file__).resolve().parents[1] / "lib/command-deadline.py"
spec = importlib.util.spec_from_file_location("worktree_simulator_registry", REGISTRY_SCRIPT)
registry = importlib.util.module_from_spec(spec)
spec.loader.exec_module(registry)


class SimulatorWorktreeTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = pathlib.Path(self.temp.name)
        self.repo = self.root / "main"
        self.repo.mkdir()
        self.git(self.repo, "init", "-q")
        self.git(self.repo, "-c", "user.name=Test", "-c", "user.email=test@example.com",
                 "commit", "--allow-empty", "-qm", "initial")
        self.worktrees = [self.root / name / "Health" for name in ("first", "second")]
        for path in self.worktrees:
            self.git(self.repo, "worktree", "add", "--detach", str(path), "HEAD")
            helper = path / "scripts/lib/worktree-simulator-registry.py"
            helper.parent.mkdir(parents=True)
            shutil.copy2(REGISTRY_SCRIPT, helper)
            shutil.copy2(DEADLINE_SCRIPT, helper.with_name("command-deadline.py"))

    def git(self, cwd, *args):
        return subprocess.run(["git", *args], cwd=cwd, check=True, capture_output=True)

    def shell(self, cwd, command, check=True, env=None):
        return subprocess.run(
            ["bash", "-c", 'source "$1"; ' + command, "test", str(SCRIPT)],
            cwd=cwd, check=check, capture_output=True, text=True, env=env,
        )

    def test_registry_simctl_deadline_inherits_all_valid_lock_descriptors(self):
        fake_bin = self.root / "fake-bin"
        fake_bin.mkdir()
        fake_xcrun = fake_bin / "xcrun"
        fake_xcrun.write_text(
            "#!/usr/bin/env python3\n"
            "import os\n"
            "for name in ('DUNE_SIM_TEST_LOCK_FD', 'DUNE_SIM_TEST_WORKTREE_LOCK_FD', 'DUNE_SIM_TEST_SLOT_LOCK_FD'):\n"
            "    os.fstat(int(os.environ[name]))\n"
            "print('descriptors-open')\n"
        )
        fake_xcrun.chmod(0o755)
        with tempfile.TemporaryFile() as repository_lock, tempfile.TemporaryFile() as worktree_lock, \
                tempfile.TemporaryFile() as slot_lock:
            environment = {
                "DUNE_SIM_TEST_LOCK_FD": str(repository_lock.fileno()),
                "DUNE_SIM_TEST_WORKTREE_LOCK_FD": str(worktree_lock.fileno()),
                "DUNE_SIM_TEST_SLOT_LOCK_FD": str(slot_lock.fileno()),
                "PATH": f"{fake_bin}:{os.environ['PATH']}",
            }
            with mock.patch.dict(os.environ, environment):
                result = registry.run_simctl("list", "devices", capture_output=True)
        self.assertEqual(result.stdout.strip(), "descriptors-open")

    def test_registry_simctl_rejects_stale_lock_descriptor(self):
        stale = tempfile.TemporaryFile()
        stale_fd = stale.fileno()
        stale.close()
        with mock.patch.dict(os.environ, {
            "DUNE_SIM_TEST_LOCK_FD": str(stale_fd),
            "DUNE_SIM_TEST_WORKTREE_LOCK_FD": "invalid",
        }):
            with self.assertRaises(OSError):
                registry.run_simctl("list", "devices", capture_output=True)

    def test_destination_does_not_emit_an_empty_id_if_clone_fails(self):
        source = "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"
        command = f"""
        ensure_worktree_simulator() {{ return 1; }}
        apply_worktree_destination 'platform=watchOS Simulator,id={source}' 'Watch' watchOS
        """
        result = self.shell(self.worktrees[0], command, check=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(result.stdout, "")

    def test_same_basename_has_distinct_stable_device_names(self):
        command = '''
        printf 'iPhone Test-wt-%s\\n' "$(_worktree_basename)"
        '''
        first = self.shell(self.worktrees[0], command).stdout.strip()
        second = self.shell(self.worktrees[1], command).stdout.strip()
        self.assertNotEqual(first, second)
        self.assertEqual(first, self.shell(self.worktrees[0], command).stdout.strip())
        self.assertRegex(first, r"^iPhone Test-wt-Health-first-[0-9a-f]{12}$")

    def test_current_and_default_cleanup_never_use_name_pattern(self):
        root = self.worktrees[0]
        for mode in ("", "--current"):
            command = f'''
            _find_simulators_matching() {{ echo unsafe >&2; return 1; }}
            cleanup_worktree_simulators {mode}
            '''
            result = self.shell(root, command)
            self.assertIn("No recorded worktree simulators", result.stdout)
            self.assertNotIn("unsafe", result.stderr)

    def test_main_checkout_preserves_source_device(self):
        result = self.shell(self.repo,
                            "ensure_worktree_simulator AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE 'iPhone Test'")
        self.assertEqual(result.stdout.strip(), "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")

    def test_dedicated_mode_requires_a_linked_worktree_and_resolved_destination(self):
        env = dict(os.environ, DUNE_REQUIRE_OWNED_SIMULATOR="1")
        result = self.shell(self.repo, "require_simulator_worktree", check=False, env=env)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("linked Git worktree", result.stderr)
        result = self.shell(self.worktrees[0],
                            "apply_worktree_destination 'platform=iOS Simulator,name=iPhone' 'iPhone' iOS",
                            check=False, env=env)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(result.stdout, "")

    def test_unrecorded_same_name_is_never_reused(self):
        result = self.shell(self.worktrees[0], '''
        _find_simulator_by_name() { echo AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE; }
        ensure_worktree_simulator 11111111-2222-3333-4444-555555555555 'iPhone Test'
        ''', check=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Refusing unrecorded simulator", result.stderr)
        self.assertEqual(result.stdout, "")

    def test_hash_failure_does_not_fall_back_to_shared_device(self):
        commands = [
            "ensure_worktree_simulator AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE 'iPhone Test'",
            "apply_worktree_destination 'id=AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE' 'iPhone Test' iOS",
            "cleanup_worktree_simulators --current",
        ]
        for command in commands:
            with self.subTest(command=command):
                result = self.shell(self.worktrees[0], "shasum() { return 1; }; " + command,
                                    check=False)
                self.assertNotEqual(result.returncode, 0)
                self.assertEqual(result.stdout, "")
                self.assertIn("Cannot compute worktree identity", result.stderr)

    def test_clone_and_reset_stop_when_simulator_lookup_fails(self):
        source = "11111111-2222-3333-4444-555555555555"
        for command in (
            f"ensure_worktree_simulator {source} 'Apple Watch Test'",
            "reset_worktree_simulator 'Apple Watch Test'",
        ):
            with self.subTest(command=command):
                result = self.shell(self.worktrees[0], '''
                _find_simulator_by_name() { return 2; }
                _simctl_bounded() { echo 'unexpected simctl call' >&2; return 1; }
                ''' + command, check=False)
                self.assertNotEqual(result.returncode, 0)
                self.assertEqual(result.stdout, "")
                self.assertIn("Could not query simulator", result.stderr)
                self.assertNotIn("unexpected simctl call", result.stderr)

    def test_name_lookup_distinguishes_no_match_from_failed_query(self):
        root = self.worktrees[0]
        no_match = self.shell(root, '''
        _simctl_bounded() { printf '{"devices":{"mock":[]}}\\n'; }
        _find_simulator_by_name 'Apple Watch Test'
        ''')
        self.assertEqual(no_match.stdout, "")
        failed = self.shell(root, '''
        _simctl_bounded() { printf '{"devices":{"mock":[]}}\\n'; return 124; }
        _find_simulator_by_name 'Apple Watch Test'
        ''', check=False)
        self.assertNotEqual(failed.returncode, 0)

    def test_malformed_successful_baseline_stops_before_simulator_mutation(self):
        root = self.worktrees[0]
        source = "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"
        trace = self.root / "simctl-calls.txt"
        env = dict(os.environ, MOCK_TRACE=str(trace))
        result = self.shell(root, f"""
        _find_simulator_by_name() {{ return 0; }}
        _simctl_bounded() {{
            printf '%s\\n' "$2" >> "$MOCK_TRACE"
            if [[ "$2" == "list" ]]; then
                printf '{{"devices":{{"mock":{{}}}}}}'
            else
                echo 'unexpected mutation' >&2
                return 1
            fi
        }}
        ensure_worktree_simulator {source} 'iPhone Test'
        """, check=False, env=env)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(result.stdout, "")
        self.assertIn("Invalid simulator baseline", result.stderr)
        self.assertEqual(trace.read_text().splitlines(), ["list"])
        self.assertNotIn("unexpected mutation", result.stderr)
        self.assertEqual(registry.read_registry(root), [])
        self.assertEqual(registry.orphan_files(root), [])

    def test_malformed_name_query_stops_clone_and_reset(self):
        root = self.worktrees[0]
        for command in (
            "ensure_worktree_simulator AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE 'iPhone Test'",
            "reset_worktree_simulator 'Apple Watch Test'",
        ):
            with self.subTest(command=command):
                result = self.shell(root, """
                _simctl_bounded() {
                    if [[ "$2" == "list" && "$4" == "available" ]]; then
                        printf '{"devices":{"mock":{}}}'
                    else
                        echo 'unexpected mutation or baseline' >&2
                        return 1
                    fi
                }
                """ + command, check=False)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("Could not query simulator", result.stderr)
                self.assertNotIn("unexpected mutation or baseline", result.stderr)

    def test_name_query_rejects_ambiguous_or_invalid_available_devices(self):
        root = self.worktrees[0]
        name = "iPhone Test"
        device = {"udid": "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE",
                  "name": name, "state": "Shutdown", "isAvailable": True}
        other = dict(device, udid="11111111-2222-3333-4444-555555555555")
        for entries in ([device, other], [dict(device, isAvailable=None)],
                        [dict(device, isAvailable="false")]):
            with self.subTest(entries=entries):
                env = dict(os.environ, MOCK_INVENTORY=json.dumps({"devices": {"mock": entries}}))
                result = self.shell(root, """
                _simctl_bounded() { printf '%s' "$MOCK_INVENTORY"; }
                _find_simulator_by_name 'iPhone Test'
                """, check=False, env=env)
                self.assertNotEqual(result.returncode, 0)
                self.assertEqual(result.stdout, "")
        env = dict(os.environ, MOCK_INVENTORY=json.dumps({"devices": {"mock": [
            device, dict(other, isAvailable=False),
        ]}}))
        result = self.shell(root, """
        _simctl_bounded() { printf '%s' "$MOCK_INVENTORY"; }
        _find_simulator_by_name 'iPhone Test'
        """, env=env)
        self.assertEqual(result.stdout.strip(), device["udid"])

    def test_registry_deletes_only_recorded_matching_device(self):
        root = self.worktrees[0]
        udid = "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"
        name = "iPhone Test" + registry.worktree_suffix(root)
        other = "11111111-2222-3333-4444-555555555555"
        state = {
            udid: {"udid": udid, "name": name, "state": "Booted"},
            other: {"udid": other, "name": "iPhone Default", "state": "Booted"},
        }

        def simctl(action, target, **_kwargs):
            if action == "shutdown":
                state[target]["state"] = "Shutdown"
            elif action == "delete":
                state.pop(target)
            return subprocess.CompletedProcess([action, target], 0)

        with mock.patch.object(registry, "devices", side_effect=lambda: state.copy()), \
                mock.patch.object(registry, "run_simctl", side_effect=simctl) as run:
            registry.record(root, udid, name, set())
            self.assertEqual(registry.cleanup(root), 0)
        self.assertEqual(registry.read_registry(root), [])
        self.assertIn(other, state)
        self.assertEqual([call.args[0] for call in run.call_args_list],
                         ["shutdown", "delete"])

    def test_named_cleanup_resets_only_owned_watch_clone(self):
        root = self.worktrees[0]
        watch_id = "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"
        phone_id = "11111111-2222-3333-4444-555555555555"
        suffix = registry.worktree_suffix(root)
        watch_name = "Apple Watch Test" + suffix
        phone_name = "iPhone Test" + suffix
        state = {
            watch_id: {"udid": watch_id, "name": watch_name, "state": "Shutdown"},
            phone_id: {"udid": phone_id, "name": phone_name, "state": "Shutdown"},
        }

        def simctl(action, target, **_kwargs):
            self.assertEqual(action, "delete")
            state.pop(target)
            return subprocess.CompletedProcess([action, target], 0)

        with mock.patch.object(registry, "devices", side_effect=lambda: state.copy()), \
                mock.patch.object(registry, "run_simctl", side_effect=simctl):
            registry.record(root, watch_id, watch_name, set())
            registry.record(root, phone_id, phone_name, set())
            self.assertEqual(registry.cleanup(root, watch_name), 0)
        self.assertNotIn(watch_id, state)
        self.assertIn(phone_id, state)
        self.assertEqual([item["udid"] for item in registry.read_registry(root)], [phone_id])

    def test_registry_preserves_name_mismatch(self):
        root = self.worktrees[0]
        udid = "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"
        name = "iPhone Test" + registry.worktree_suffix(root)
        with mock.patch.object(registry, "devices", return_value={
                udid: {"udid": udid, "name": name, "state": "Shutdown"}}):
            registry.record(root, udid, name, set())
        with mock.patch.object(registry, "devices", return_value={
                udid: {"udid": udid, "name": "Reassigned", "state": "Shutdown"}}), \
                mock.patch.object(registry, "run_simctl") as run:
            self.assertEqual(registry.cleanup(root), 1)
        run.assert_not_called()
        self.assertEqual(len(registry.read_registry(root)), 1)

    def test_preexisting_or_unverified_device_is_never_deleted(self):
        root = self.worktrees[0]
        udid = "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"
        name = "iPhone Test" + registry.worktree_suffix(root)
        current = {udid: {"udid": udid, "name": name, "state": "Shutdown"}}
        with self.assertRaises(ValueError):
            registry.record(root, udid, name, {udid})
        registry.write_registry(root, [
            {"udid": udid, "name": name, "worktree": str(root.resolve())}])
        with mock.patch.object(registry, "devices", return_value=current), \
                mock.patch.object(registry, "run_simctl") as run:
            self.assertEqual(registry.cleanup(root), 1)
        run.assert_not_called()
        self.assertEqual(len(registry.read_registry(root)), 1)

    def test_clone_records_ownership_and_owned_cleanup_removes_it(self):
        root = self.worktrees[0]
        bin_dir = self.root / "bin"
        bin_dir.mkdir()
        xcrun = bin_dir / "xcrun"
        xcrun.write_text('''#!/usr/bin/env python3
import json, os, pathlib, sys
path = pathlib.Path(os.environ["MOCK_SIMULATORS"])
state = json.loads(path.read_text())
args = sys.argv[2:]
if args[:2] == ["list", "devices"]:
    print(json.dumps({"devices": {"mock": list(state.values())}}))
elif args[0] == "clone":
    udid = "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"
    state[udid] = {"udid": udid, "name": args[2], "state": "Shutdown"}
    print(udid)
elif args[0] == "delete":
    state.pop(args[1], None)
elif args[0] == "shutdown" and args[1] in state:
    state[args[1]]["state"] = "Shutdown"
path.write_text(json.dumps(state))
''')
        xcrun.chmod(0o755)
        state_path = self.root / "devices.json"
        source_udid = "11111111-2222-3333-4444-555555555555"
        state_path.write_text(json.dumps({source_udid: {
            "udid": source_udid, "name": "iPhone Source", "state": "Shutdown"}}))
        env = os.environ.copy()
        env["PATH"] = str(bin_dir) + os.pathsep + env["PATH"]
        env["MOCK_SIMULATORS"] = str(state_path)

        created = self.shell(root,
                             f"ensure_worktree_simulator {source_udid} 'iPhone Test'",
                             env=env).stdout.strip()
        self.assertEqual(created, "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")
        self.assertEqual(len(registry.read_registry(root)), 1)
        self.shell(root, "cleanup_worktree_simulators --owned", env=env)
        remaining = json.loads(state_path.read_text())
        self.assertEqual(set(remaining), {source_udid})

    def test_dedicated_mode_creates_without_shutting_down_the_template(self):
        root, other = self.worktrees
        source = "11111111-2222-3333-4444-555555555555"
        created = "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"
        runtime = "com.apple.CoreSimulator.SimRuntime.iOS-27-0"
        device_type = "com.apple.CoreSimulator.SimDeviceType.iPhone-17"
        state_path = self.root / "dedicated-devices.json"
        call_path = self.root / "simctl-calls.jsonl"
        state_path.write_text(json.dumps({source: {"udid": source, "name": "iPhone Test",
                                                "deviceTypeIdentifier": device_type, "state": "Booted"}}))
        bin_dir = self.root / "dedicated-bin"
        bin_dir.mkdir()
        xcrun = bin_dir / "xcrun"
        xcrun.write_text(f'''#!/usr/bin/env python3
import json, os, pathlib, sys
state_file = pathlib.Path(os.environ["MOCK_SIMULATORS"])
state = json.loads(state_file.read_text())
args = sys.argv[2:]
with open(os.environ["SIMCTL_CALLS"], "a") as calls:
    calls.write(json.dumps(args) + "\\n")
if args[:2] == ["list", "devices"]:
    print(json.dumps({{"devices": {{"{runtime}": list(state.values())}}}}))
elif args[0] == "create":
    assert args[2:] == ["{device_type}", "{runtime}"]
    state["{created}"] = {{"udid": "{created}", "name": args[1], "state": "Shutdown",
                           "deviceTypeIdentifier": args[2]}}
    state_file.write_text(json.dumps(state))
    print("{created}")
else:
    sys.exit(1)
''')
        xcrun.chmod(0o755)
        env = dict(os.environ, PATH=f"{bin_dir}{os.pathsep}{os.environ['PATH']}",
                   DUNE_REQUIRE_OWNED_SIMULATOR="1", MOCK_SIMULATORS=str(state_path),
                   SIMCTL_CALLS=str(call_path))
        command = f"ensure_worktree_simulator {source} 'iPhone Test'"
        self.assertEqual(self.shell(root, command, env=env).stdout.strip(), created)
        self.assertEqual(self.shell(root, command, env=env).stdout.strip(), created)
        self.shell(root, f"require_owned_simulator {created}", env=env)
        self.assertEqual(self.shell(root, f"apply_worktree_destination 'id={created}' 'iPhone Test' iOS explicit",
                                    env=env).stdout.strip(), f"platform=iOS Simulator,id={created}")
        for udid, platform in ((source, "iOS"), (created, "watchOS")):
            result = self.shell(root, f"apply_worktree_destination 'id={udid}' 'Test' {platform} explicit",
                                check=False, env=env)
            self.assertNotEqual(result.returncode, 0)
            self.assertEqual(result.stdout, "")
        self.assertNotEqual(self.shell(other, f"require_owned_simulator {created}", check=False, env=env).returncode, 0)
        self.assertNotEqual(self.shell(root, f"require_owned_simulator {source}", check=False, env=env).returncode, 0)
        self.assertEqual(json.loads(state_path.read_text())[source]["state"], "Booted")
        actions = [json.loads(line)[0] for line in call_path.read_text().splitlines()]
        self.assertEqual(actions.count("create"), 1)
        self.assertTrue(set(actions) <= {"create", "list"})

    def test_dedicated_names_distinguish_same_model_across_runtimes_and_types(self):
        command = "_dedicated_simulator_name 'iPhone Test' '{runtime}' '{device_type}'"
        root = self.worktrees[0]
        names = [self.shell(root, command.format(runtime=runtime, device_type=device_type)).stdout.strip()
                 for runtime, device_type in (("iOS-27-0", "iPhone-17"), ("iOS-27-1", "iPhone-17"),
                                              ("iOS-27-0", "iPhone-17-Pro"))]
        self.assertEqual(len(set(names)), 3)
        self.assertTrue(all(name.endswith(registry.worktree_suffix(root)) for name in names))

    def test_identity_rejects_ambiguous_or_unavailable_inventory(self):
        udid = "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"
        runtime = "com.apple.CoreSimulator.SimRuntime.iOS-27-0"
        device = {"udid": udid, "name": "iPhone Test", "state": "Shutdown", "isAvailable": True,
                  "deviceTypeIdentifier": "com.apple.CoreSimulator.SimDeviceType.iPhone-17"}
        self.assertEqual(registry.find_identity(json.dumps({"devices": {runtime: [device]}}), udid),
                         (udid, device["name"], runtime, device["deviceTypeIdentifier"]))
        for entries in ([device, device], [dict(device, isAvailable=False)], [dict(device, isAvailable="true")]):
            with self.subTest(entries=entries), self.assertRaises(ValueError):
                registry.find_identity(json.dumps({"devices": {runtime: entries}}), udid)

    def test_failed_clone_records_partial_device_and_never_uses_shared_source(self):
        root = self.worktrees[0]
        bin_dir = self.root / "partial-bin"
        bin_dir.mkdir()
        xcrun = bin_dir / "xcrun"
        xcrun.write_text('''#!/usr/bin/env python3
import json, os, pathlib, sys
path = pathlib.Path(os.environ["MOCK_SIMULATORS"])
state = json.loads(path.read_text())
args = sys.argv[2:]
if args[:2] == ["list", "devices"]:
    print(json.dumps({"devices": {"mock": list(state.values())}}))
elif args[0] == "clone":
    udid = "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"
    state[udid] = {"udid": udid, "name": args[2], "state": "Shutdown"}
    path.write_text(json.dumps(state))
    sys.exit(124)
elif args[0] == "shutdown" and args[1] in state:
    state[args[1]]["state"] = "Shutdown"
path.write_text(json.dumps(state))
''')
        xcrun.chmod(0o755)
        source = "11111111-2222-3333-4444-555555555555"
        created = "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"
        state_path = self.root / "partial-devices.json"
        state_path.write_text(json.dumps({source: {
            "udid": source, "name": "iPhone Source", "state": "Shutdown"}}))
        env = os.environ.copy()
        env["PATH"] = str(bin_dir) + os.pathsep + env["PATH"]
        env["MOCK_SIMULATORS"] = str(state_path)
        result = self.shell(root, f"ensure_worktree_simulator {source} 'iPhone Test'",
                            check=False, env=env)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(result.stdout, "")
        self.assertIn("Recorded partial clone", result.stderr)
        self.assertEqual([item["udid"] for item in registry.read_registry(root)], [created])
        self.assertEqual(set(json.loads(state_path.read_text())), {source, created})

    def test_cleanup_keeps_failed_record_and_continues_to_next_device(self):
        root = self.worktrees[0]
        first = "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"
        second = "11111111-2222-3333-4444-555555555555"
        suffix = registry.worktree_suffix(root)
        state = {
            first: {"udid": first, "name": "iPhone" + suffix, "state": "Shutdown"},
            second: {"udid": second, "name": "Watch" + suffix, "state": "Shutdown"},
        }
        with mock.patch.object(registry, "devices", side_effect=lambda: state.copy()):
            registry.record(root, first, state[first]["name"], set())
            registry.record(root, second, state[second]["name"], set())

        def simctl(action, udid, **_kwargs):
            if udid == first:
                raise subprocess.CalledProcessError(1, [action, udid])
            state.pop(udid)
            return subprocess.CompletedProcess([action, udid], 0)

        with mock.patch.object(registry, "devices", side_effect=lambda: state.copy()), \
                mock.patch.object(registry, "run_simctl", side_effect=simctl):
            self.assertEqual(registry.cleanup(root), 1)
        self.assertEqual([item["udid"] for item in registry.read_registry(root)], [first])
        self.assertEqual(set(state), {first})

    def test_malformed_device_inventory_preserves_ownership_evidence(self):
        root = self.worktrees[0]
        udid = "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"
        name = "iPhone" + registry.worktree_suffix(root)
        record = {"udid": udid, "name": name, "worktree": str(root.resolve()),
                  "preclone_verified": True}
        registry.write_registry(root, [record])
        registry.mark_orphan(root, udid, name)
        registry_before = registry.registry_path(root).read_bytes()
        marker = registry.orphan_files(root)[0]
        marker_before = marker.read_bytes()
        device = {"udid": udid, "name": name, "state": "Shutdown"}
        malformed = [
            None, [], {}, {"devices": None}, {"devices": []},
            {"devices": {"mock": {}}}, {"devices": {"mock": ""}},
            {"devices": {"mock": None}}, {"devices": {"mock": [None]}},
            {"devices": {"mock": [{}]}},
            {"devices": {"mock": [{"udid": "invalid"}]}},
            {"devices": {"mock": [{"udid": udid, "state": "Shutdown"}]}},
            {"devices": {"mock": [{"udid": udid, "name": name}]}},
            {"devices": {"mock": [dict(device, isAvailable=None)]}},
            {"devices": {"mock": [dict(device, isAvailable="false")]}},
            {"devices": {"mock": [device, device]}},
            {"devices": {"mock": [device], "other": [dict(device, udid=udid.lower())]}},
        ]
        for response in malformed:
            with self.subTest(response=response):
                registry.registry_path(root).write_bytes(registry_before)
                marker.write_bytes(marker_before)
                output = subprocess.CompletedProcess([], 0, json.dumps(response))
                with mock.patch.object(registry, "run_simctl", return_value=output) as run, \
                        mock.patch.object(registry.sys, "argv", ["registry", "cleanup", str(root)]), \
                        contextlib.redirect_stderr(io.StringIO()) as stderr:
                    self.assertEqual(registry.main(), 1)
                run.assert_called_once_with("list", "devices", "-j", capture_output=True)
                self.assertIn("Simulator registry error:", stderr.getvalue())
                self.assertEqual(registry.registry_path(root).read_bytes(), registry_before)
                self.assertEqual(marker.read_bytes(), marker_before)

    def test_malformed_baseline_rejects_registration_and_rollback(self):
        root = self.worktrees[0]
        udid = "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"
        name = "iPhone" + registry.worktree_suffix(root)
        baseline = self.root / "baseline.json"
        baseline.write_text('{"devices":{"mock":{}}}')
        for operation, args in [
            ("record", [udid, name]),
            ("rollback-safe", [udid, name]),
            ("reconcile-clone", [name]),
        ]:
            with self.subTest(operation=operation):
                with mock.patch.object(registry, "run_simctl") as run, \
                        mock.patch.object(registry.sys, "argv",
                                          ["registry", operation, str(root), *args, str(baseline)]), \
                        contextlib.redirect_stderr(io.StringIO()) as stderr:
                    self.assertEqual(registry.main(), 1)
                run.assert_not_called()
                self.assertIn("Simulator registry error:", stderr.getvalue())
                self.assertEqual(registry.read_registry(root), [])

    def test_duplicate_json_keys_cannot_erase_ownership_evidence(self):
        root = self.worktrees[0]
        udid = "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"
        name = "iPhone" + registry.worktree_suffix(root)
        registry.write_registry(root, [{"udid": udid, "name": name,
                                        "worktree": str(root.resolve()), "preclone_verified": True}])
        registry.mark_orphan(root, udid, name)
        device = json.dumps({"udid": udid, "name": name, "state": "Shutdown"})
        duplicate = '{"devices":{"mock":[' + device + '],"mock":[]}}'
        duplicate_top_level = '{"devices":{"mock":[' + device + ']},"devices":{}}'
        duplicate_id = '{"devices":{"mock":[{"udid":"' + udid + '","udid":"invalid"}]}}'
        before = registry.registry_path(root).read_bytes()
        marker_before = registry.orphan_files(root)[0].read_bytes()
        for response in (duplicate, duplicate_top_level, duplicate_id):
            with self.subTest(response=response):
                output = subprocess.CompletedProcess([], 0, response)
                with mock.patch.object(registry, "run_simctl", return_value=output) as run:
                    with self.assertRaisesRegex(ValueError, "duplicate simctl JSON key"):
                        registry.cleanup(root)
                run.assert_called_once_with("list", "devices", "-j", capture_output=True)
                self.assertEqual(registry.registry_path(root).read_bytes(), before)
                self.assertEqual(registry.orphan_files(root)[0].read_bytes(), marker_before)
                baseline = self.root / "baseline.json"
                baseline.write_text(response)
                with self.assertRaisesRegex(ValueError, "duplicate simctl JSON key"):
                    registry.read_baseline(str(baseline))

    def test_mixed_case_udid_registration_and_orphan_reuse(self):
        root = self.worktrees[0]
        udid = "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"
        name = "iPhone Test" + registry.worktree_suffix(root)
        output = subprocess.CompletedProcess([], 0, json.dumps({"devices": {"mock": [
            {"udid": udid.lower(), "name": name, "state": "Shutdown"},
        ]}}))
        with mock.patch.object(registry, "run_simctl", return_value=output):
            self.assertEqual(registry.reconcile_clone(root, name, set()), 0)
            registry.record(root, udid.lower(), name, set())
            self.assertTrue(registry.is_recorded(root, udid.lower(), name))
        self.assertEqual(len(registry.read_registry(root)), 1)
        registry.mark_orphan(root, udid, name)
        self.assertTrue(registry.is_orphan(root, udid.lower()))
        result = self.shell(root, f"""
        _find_simulator_by_name() {{ echo {udid.lower()}; }}
        ensure_worktree_simulator 11111111-2222-3333-4444-555555555555 'iPhone Test'
        """, check=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("unresolved orphan marker", result.stderr)

    def test_valid_empty_inventory_clears_absent_ownership_evidence(self):
        root = self.worktrees[0]
        udid = "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"
        name = "iPhone" + registry.worktree_suffix(root)
        registry.write_registry(root, [{"udid": udid, "name": name,
                                        "worktree": str(root.resolve()), "preclone_verified": True}])
        registry.mark_orphan(root, udid, name)
        output = subprocess.CompletedProcess([], 0, '{"devices":{"mock":[]}}')
        with mock.patch.object(registry, "run_simctl", return_value=output) as run:
            self.assertEqual(registry.cleanup(root), 0)
        run.assert_called_once_with("list", "devices", "-j", capture_output=True)
        self.assertEqual(registry.read_registry(root), [])
        self.assertFalse(registry.is_orphan(root, udid))

    def test_unconfirmed_delete_preserves_registration_on_malformed_inventory(self):
        root = self.worktrees[0]
        udid = "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"
        name = "iPhone" + registry.worktree_suffix(root)
        record = {"udid": udid, "name": name, "worktree": str(root.resolve()),
                  "preclone_verified": True}
        registry.write_registry(root, [record])
        # The delete command returned success but the subsequent readback is invalid.
        initial = subprocess.CompletedProcess([], 0, json.dumps({"devices": {"mock": [
            {"udid": udid.lower(), "name": name, "state": "Shutdown"},
        ]}}))
        deletion = subprocess.CompletedProcess([], 0)
        malformed = subprocess.CompletedProcess([], 0, '{"devices":{"mock":{}}}')
        with mock.patch.object(registry, "run_simctl", side_effect=[initial, deletion, malformed]) as run:
            self.assertEqual(registry.cleanup(root), 1)
        self.assertEqual(run.call_args_list, [
            mock.call("list", "devices", "-j", capture_output=True),
            mock.call("delete", udid),
            mock.call("list", "devices", "-j", capture_output=True),
        ])
        self.assertEqual(registry.read_registry(root), [record])

    def test_cleanup_preserves_registry_when_device_listing_fails(self):
        root = self.worktrees[0]
        udid = "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"
        name = "iPhone" + registry.worktree_suffix(root)
        with mock.patch.object(registry, "devices", return_value={
                udid: {"udid": udid, "name": name, "state": "Shutdown"}}):
            registry.record(root, udid, name, set())
        with mock.patch.object(registry, "devices", side_effect=OSError("simctl unavailable")):
            with self.assertRaises(OSError):
                registry.cleanup(root)
        self.assertEqual(len(registry.read_registry(root)), 1)

    def test_concurrent_clone_records_are_both_retained(self):
        root = self.worktrees[0]
        suffix = registry.worktree_suffix(root)
        records = [
            ("AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE", "iPhone" + suffix),
            ("11111111-2222-3333-4444-555555555555", "Watch" + suffix),
        ]
        state = {udid: {"udid": udid, "name": name, "state": "Shutdown"}
                 for udid, name in records}
        start = threading.Barrier(2)

        def write(item):
            start.wait()
            registry.record(root, item[0], item[1], set())

        def slow_devices():
            time.sleep(0.05)
            return state.copy()

        with mock.patch.object(registry, "devices", side_effect=slow_devices):
            with ThreadPoolExecutor(max_workers=2) as pool:
                list(pool.map(write, records))
        self.assertEqual({item["udid"] for item in registry.read_registry(root)},
                         {udid for udid, _ in records})

    def test_cleanup_keeps_record_when_delete_is_not_confirmed(self):
        root = self.worktrees[0]
        udid = "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"
        name = "iPhone" + registry.worktree_suffix(root)
        current = {udid: {"udid": udid, "name": name, "state": "Shutdown"}}
        with mock.patch.object(registry, "devices", return_value=current):
            registry.record(root, udid, name, set())
        with mock.patch.object(registry, "devices", return_value=current), \
                mock.patch.object(registry, "run_simctl", return_value=subprocess.CompletedProcess([], 0)):
            self.assertEqual(registry.cleanup(root), 1)
        self.assertEqual(len(registry.read_registry(root)), 1)

    def test_orphan_marker_falls_back_when_worktree_marker_path_is_blocked(self):
        root = self.worktrees[0]
        udid = "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"
        name = "iPhone" + registry.worktree_suffix(root)
        local_dir, fallback_dir = registry.orphan_directories(root)
        local_dir.parent.mkdir(parents=True, exist_ok=True)
        local_dir.write_text("blocked")
        self.addCleanup(shutil.rmtree, fallback_dir, ignore_errors=True)
        registry.mark_orphan(root, udid, name)
        self.assertTrue((fallback_dir / f"{udid}.json").is_file())
        self.assertTrue(registry.is_orphan(root, udid))

    def test_failed_registration_reports_untracked_clone_when_rollback_fails(self):
        source = "11111111-2222-3333-4444-555555555555"
        created = "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"
        command = f'''
        xcrun() {{
            case "$2" in
                list) printf '{{"devices":{{"mock":[{{"udid":"{source}","name":"Source","state":"Shutdown"}}]}}}}\\n' ;;
                shutdown) return 0 ;;
                clone) echo {created} ;;
                delete) return 1 ;;
            esac
        }}
        _simctl_bounded() {{
            shift
            xcrun simctl "$@"
        }}
        python3() {{
            if [[ "$1" == */worktree-simulator-registry.py &&
                  ( "$2" == record || "$2" == rollback-safe || "$2" == absent ) ]]; then
                return 1
            fi
            command python3 "$@"
        }}
        ensure_worktree_simulator {source} 'iPhone Test'
        '''
        result = self.shell(self.worktrees[0], command, check=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Untracked simulator", result.stderr)
        self.assertIn(created, result.stderr)
        self.assertTrue(registry.is_orphan(self.worktrees[0], created), result.stderr)
        with mock.patch.object(registry, "devices", return_value={created: {
                "udid": created, "name": "iPhone Test" + registry.worktree_suffix(self.worktrees[0]),
                "state": "Shutdown"}}):
            self.assertEqual(registry.cleanup(self.worktrees[0]), 1)
        reuse = self.shell(self.worktrees[0], f'''
        _find_simulator_by_name() {{ echo {created}; }}
        ensure_worktree_simulator {source} 'iPhone Test'
        ''', check=False)
        self.assertNotEqual(reuse.returncode, 0)
        self.assertIn("unresolved orphan marker", reuse.stderr)


if __name__ == "__main__":
    unittest.main()
