"""Behavior and real Git fixtures for conservative UI gate planning."""

from contextlib import redirect_stderr, redirect_stdout
import importlib.util
import io
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location("plan_ui_tests", ROOT / "scripts/plan-ui-tests.py")
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


class PlanTests(unittest.TestCase):
    def plan(self, *paths):
        return MODULE.make_plan(list(paths), ROOT)

    def test_document_only_does_not_launch_ui(self):
        plan = self.plan("docs/plan.md", "AGENTS.md", ".codex/skill-compat.md")
        self.assertEqual(plan["commands"], [])
        self.assertEqual(plan["status"], "planned-not-executed")

    def test_non_mapped_changes_do_not_read_ui_test_sources(self):
        for paths in (
            (),
            ("docs/plan.md",),
            ("scripts/plan-ui-tests.py",),
            ("DUNE/Presentation/NewFeature/A.swift",),
            ("DUNE/Presentation/Life/help.md",),
        ):
            with self.subTest(paths=paths), patch.object(MODULE, "known_classes") as scan:
                self.plan(*paths)
                scan.assert_not_called()

    def test_empty_scan_is_reused_for_multiple_mapped_paths(self):
        with patch.object(MODULE, "known_classes", return_value=set()) as scan:
            plan = self.plan("DUNE/Presentation/Life/A.swift", "DUNE/Presentation/Sleep/B.swift")
        scan.assert_called_once_with(ROOT)
        self.assertEqual(plan["platforms"]["ios"]["mode"], "full")
        self.assertEqual(plan["platforms"]["watch"]["mode"], "full")

    def test_app_markdown_is_not_document_exemption(self):
        self.assertEqual(self.plan("DUNE/Resources/help.md")["platforms"]["ios"]["mode"], "full")

    def test_feature_viewmodel_gets_smoke_and_related_suites(self):
        plan = self.plan("DUNE/Presentation/Life/LifeViewModel.swift")
        self.assertEqual(plan["platforms"]["ios"]["mode"], "targeted")
        self.assertEqual(plan["platforms"]["watch"]["mode"], "skip")
        argv = plan["commands"][0]["argv"]
        self.assertIn("--smoke", argv)
        self.assertIn("DUNEUITests/LifeRegressionTests", argv)

    def test_multiple_features_union_without_duplicate_selectors(self):
        plan = self.plan("DUNE/Presentation/Sleep/A.swift", "DUNE/Presentation/Wellness/B.swift")
        selectors = plan["platforms"]["ios"]["selectors"]
        self.assertEqual(len(selectors), len(set(selectors)))
        self.assertIn("DUNEUITests/SleepDetailSmokeTests", selectors)
        self.assertIn("DUNEUITests/WellnessRegressionTests", selectors)

    def test_all_mappings_reference_existing_classes(self):
        classes = MODULE.known_classes(ROOT)
        for feature, suites in MODULE.FEATURE_SUITES.items():
            with self.subTest(feature=feature):
                self.assertTrue(set(suites).issubset(classes))

    def test_missing_suite_falls_back_to_full(self):
        with tempfile.TemporaryDirectory() as directory:
            plan = MODULE.make_plan(["DUNE/Presentation/Life/A.swift"], Path(directory))
        self.assertEqual(plan["platforms"]["ios"]["mode"], "full")

    def test_shared_unknown_and_domain_never_skip(self):
        for path in ("DUNE/Presentation/Shared/Charts/A.swift", "DUNE/App/ContentView.swift",
                     "DUNE/Domain/UseCases/A.swift", "DUNE/Data/Persistence/Models/A.swift",
                     "DUNE/Presentation/NewFeature/A.swift", "DUNE/project.yml",
                     "Shared/Resources/Localizable.xcstrings", "new-root/config.json"):
            with self.subTest(path=path):
                plan = self.plan(path)
                self.assertEqual(plan["platforms"]["ios"]["mode"], "full")
                self.assertEqual(plan["platforms"]["watch"]["mode"], "full")

    def test_full_dominates_feature_and_clears_selectors(self):
        plan = self.plan("DUNE/Presentation/Life/A.swift", "DUNE/App/ContentView.swift")
        self.assertEqual(plan["commands"][0]["argv"], ["scripts/test-ui.sh"])
        self.assertEqual(plan["platforms"]["ios"]["selectors"], [])

    def test_watch_tests_use_watch_runner(self):
        plan = self.plan("DUNEWatchUITests/HomeTests.swift")
        self.assertEqual(plan["commands"], [{"platform": "watch", "argv": ["scripts/test-watch-ui.sh"]}])

    def test_watch_app_includes_companion_regression(self):
        plan = self.plan("DUNEWatch/ContentView.swift")
        self.assertEqual(len(plan["commands"]), 2)

    def test_unit_test_only_has_unit_obligation_but_no_ui(self):
        plan = self.plan("DUNETests/CalculationTests.swift")
        self.assertEqual(plan["commands"], [])
        self.assertIn("unit tests", plan["changes"][0]["reason"])

    def test_gate_tooling_requires_contracts_without_app_ui(self):
        plan = self.plan(*MODULE.UI_GATE_TOOLING)
        self.assertEqual(plan["commands"], [])
        self.assertEqual(plan["platforms"]["ios"]["mode"], "skip")
        self.assertEqual(plan["platforms"]["watch"]["mode"], "skip")
        self.assertTrue(any("contract tests" in item for item in plan["additional_validation"]))
        self.assertTrue(any("launch/install/seed" in item for item in plan["additional_validation"]))

    def test_tooling_does_not_hide_app_changes(self):
        plan = self.plan("scripts/plan-ui-tests.py", "DUNE/App/ContentView.swift")
        self.assertEqual(plan["platforms"]["ios"]["mode"], "full")

    def test_codex_tooling_is_an_exact_allowlist_with_contract_obligation(self):
        plan = self.plan(*MODULE.CODEX_TOOLING)
        self.assertEqual(plan["commands"], [])
        self.assertTrue(any("contract tests" in item for item in plan["additional_validation"]))
        for path in ("scripts/codex-new.py", "scripts/tests/test_unknown.py",
                     "scripts/lib/simulator-worktree.sh"):
            self.assertEqual(self.plan(path)["platforms"]["ios"]["mode"], "full")

    def test_codex_tooling_mixed_with_watch_app_still_requires_both(self):
        plan = self.plan("scripts/codex-pipeline.py", "DUNEWatch/ContentView.swift")
        self.assertEqual(plan["platforms"]["ios"]["mode"], "full")
        self.assertEqual(plan["platforms"]["watch"]["mode"], "full")

    def test_workflow_requires_execution_evidence_before_skip(self):
        self.assertEqual(self.plan(MODULE.UI_WORKFLOW)["platforms"]["ios"]["mode"], "full")
        self.assertEqual(MODULE.make_plan([MODULE.UI_WORKFLOW], ROOT,
                                         workflow_selection_only=True)["commands"], [])

    def test_shared_helpers_and_unknown_tooling_are_full(self):
        for path in ("scripts/lib/simulator-boot.sh", "DUNEUITests/Helpers/UITestBaseCase.swift"):
            with self.subTest(path=path):
                self.assertEqual(self.plan(path)["platforms"]["ios"]["mode"], "full")

    def test_other_targets_require_additional_validation(self):
        self.assertTrue(self.plan("DUNEVision/App.swift")["additional_validation"])


class GitChangeTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory(prefix="ui plan ")
        self.addCleanup(self.directory.cleanup)
        self.root = Path(self.directory.name)
        self.git("init", "-b", "main")
        self.git("config", "user.email", "fixture@example.test")
        self.git("config", "user.name", "Fixture")
        self.write("DUNE/App/A.swift", "old\n")
        self.write(".gitignore", "ignored/\n")
        self.git("add", ".")
        self.git("commit", "-m", "baseline")
        self.git("switch", "-c", "feature")

    def git(self, *args):
        return MODULE.git(self.root, *args)

    def write(self, path, content):
        destination = self.root / path
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_text(content)

    def test_clean_change_set(self):
        self.assertEqual(MODULE.changed_files(self.root, "main")[1], [])

    def test_committed_staged_unstaged_and_untracked(self):
        self.write("committed.txt", "one")
        self.git("add", "committed.txt")
        self.git("commit", "-m", "feature")
        self.write("staged.txt", "two")
        self.git("add", "staged.txt")
        self.write("DUNE/App/A.swift", "changed\n")
        self.write("untracked with spaces.swift", "three")
        self.write("ignored/output.log", "ignored")
        self.assertEqual(MODULE.changed_files(self.root, "main")[1],
                         ["DUNE/App/A.swift", "committed.txt", "staged.txt", "untracked with spaces.swift"])

    def test_cli_preserves_non_utf8_git_paths_in_valid_json(self):
        script = self.root / "scripts/plan-ui-tests.py"
        script.parent.mkdir()
        shutil.copyfile(ROOT / "scripts/plan-ui-tests.py", script)
        raw_path = b"DUNE/App/asset-\xff"
        display_path = r"DUNE/App/asset-\xff"
        korean_path = "docs/한글.md"
        blob = self.git("rev-parse", "HEAD:DUNE/App/A.swift").strip()
        index_records = b"".join(
            b"100644 " + blob + b"\t" + path + b"\0"
            for path in (raw_path, display_path.encode(), korean_path.encode())
        )
        # Populate Git's index directly so the fixture also works on macOS.
        subprocess.run(["git", "update-index", "-z", "--index-info"], cwd=self.root,
                       input=index_records, capture_output=True, check=True)

        result = subprocess.run([sys.executable, str(script), "--base", "main"],
                                cwd=self.root, capture_output=True)
        self.assertEqual(result.returncode, 0, result.stderr.decode())
        plan = json.loads(result.stdout.decode("utf-8"))
        # A successful strict encoding also rules out escaped lone surrogates.
        json.dumps(plan, ensure_ascii=False).encode("utf-8")
        self.assertEqual({platform: scope["mode"] for platform, scope in plan["platforms"].items()},
                         {"ios": "full", "watch": "full"})
        rows = [row for row in plan["changes"] if row["path"] == display_path]
        self.assertCountEqual([row.get("path_bytes_hex") for row in rows], [None, raw_path.hex()])
        korean_row = next(row for row in plan["changes"] if row["path"] == korean_path)
        self.assertNotIn("path_bytes_hex", korean_row)

    def test_cli_rejects_head_moved_after_collecting_paths(self):
        make_plan = MODULE.make_plan

        def commit_during_planning(*args, **kwargs):
            self.write("DUNE/App/A.swift", "new commit\n")
            self.git("add", "DUNE/App/A.swift")
            self.git("commit", "-m", "change app during planning")
            return make_plan(*args, **kwargs)

        stdout, stderr = io.StringIO(), io.StringIO()
        script = self.root / "scripts/plan-ui-tests.py"
        with patch.object(MODULE, "__file__", str(script)), \
                patch.object(sys, "argv", [str(script), "--base", "main"]), \
                patch.object(MODULE, "make_plan", side_effect=commit_during_planning), \
                redirect_stdout(stdout), redirect_stderr(stderr):
            result = MODULE.main()

        self.assertEqual(result, 1, stdout.getvalue())
        self.assertEqual(stdout.getvalue(), "")
        self.assertIn("HEAD changed during planning", stderr.getvalue())

    def test_staged_app_change_survives_worktree_revert(self):
        path = "DUNE/App/A.swift"
        self.write(path, "staged\n")
        self.git("add", path)
        self.write(path, "old\n")

        _, paths = MODULE.changed_files(self.root, "main")
        self.assertEqual(paths, [path])
        self.assertEqual(MODULE.make_plan(paths, ROOT)["platforms"]["ios"]["mode"], "full")

    def test_committed_app_change_survives_staged_revert(self):
        path = "DUNE/App/A.swift"
        self.write(path, "committed\n")
        self.git("add", path)
        self.git("commit", "-m", "app change")
        self.write(path, "old\n")
        self.git("add", path)

        self.assertEqual(MODULE.changed_files(self.root, "main")[1], [path])

    def test_rename_preserves_old_and_new_paths(self):
        self.git("mv", "DUNE/App/A.swift", "DUNE/App/Renamed.swift")
        self.assertEqual(MODULE.changed_files(self.root, "main")[1],
                         ["DUNE/App/A.swift", "DUNE/App/Renamed.swift"])

    def test_deleted_global_file_cannot_disappear_from_gate(self):
        self.git("rm", "DUNE/App/A.swift")
        paths = MODULE.changed_files(self.root, "main")[1]
        self.assertEqual(MODULE.make_plan(paths, ROOT)["platforms"]["ios"]["mode"], "full")

    def test_invalid_base_fails_instead_of_empty_selection(self):
        with self.assertRaises(subprocess.CalledProcessError):
            MODULE.changed_files(self.root, "missing")

    def test_main_advancement_uses_merge_base(self):
        self.git("switch", "main")
        self.write("main-only.txt", "upstream")
        self.git("add", ".")
        self.git("commit", "-m", "upstream")
        self.git("switch", "feature")
        self.assertEqual(MODULE.changed_files(self.root, "main")[1], [])

    def test_workflow_execution_change_cannot_be_skipped(self):
        original = ("jobs:\n  ios-ui-tests:\n    if: true\n    runs-on: macos-15\n"
                    "    steps:\n      - run: scripts/test-ui.sh --smoke\n"
                    "  watch-ui-tests:\n    runs-on: macos-15\n"
                    "    steps:\n      - run: scripts/test-watch-ui.sh --smoke\n")
        self.write(MODULE.UI_WORKFLOW, original)
        self.git("add", ".")
        self.git("commit", "-m", "workflow baseline")
        self.write(MODULE.UI_WORKFLOW, original.replace("if: true", "needs: scope\n    if: false"))
        self.assertTrue(MODULE.workflow_execution_unchanged(self.root, "HEAD"))
        for content in (original.replace("--smoke", "--smoke --no-regen"),
                        original.replace("macos-15", "macos-14"),
                        "env:\n  DAILVE_IOS_OS: '27.0'\n" + original,
                        original.replace("  watch-ui-tests:", "  renamed-job:")):
            self.write(MODULE.UI_WORKFLOW, content)
            self.assertFalse(MODULE.workflow_execution_unchanged(self.root, "HEAD"))
        (self.root / MODULE.UI_WORKFLOW).unlink()
        self.assertFalse(MODULE.workflow_execution_unchanged(self.root, "HEAD"))

        self.write(MODULE.UI_WORKFLOW, original.replace("if: true", "if: false"))
        self.git("add", MODULE.UI_WORKFLOW)
        self.write(MODULE.UI_WORKFLOW, original)
        self.assertTrue(MODULE.workflow_execution_unchanged(self.root, "HEAD"))

        self.write(MODULE.UI_WORKFLOW, original.replace("macos-15", "macos-14"))
        self.git("add", MODULE.UI_WORKFLOW)
        self.write(MODULE.UI_WORKFLOW, original)
        baseline = self.git("rev-parse", "HEAD").decode().strip()
        self.assertFalse(MODULE.workflow_execution_unchanged(self.root, baseline))

        self.git("commit", "-m", "workflow execution change")
        self.git("add", MODULE.UI_WORKFLOW)
        self.assertFalse(MODULE.workflow_execution_unchanged(self.root, baseline))


    def test_real_workflow_changes_outside_ui_jobs_require_review(self):
        original = (ROOT / MODULE.UI_WORKFLOW).read_text()
        self.write(MODULE.UI_WORKFLOW, original)
        self.git("add", MODULE.UI_WORKFLOW)
        self.git("commit", "-m", "production workflow baseline")

        cases = {
            "scope output": original.replace(
                "ios: ${{ steps.scope.outputs.ios }}",
                "ios: ${{ steps.scope.outputs.watch }}",
            ),
            "new job": original + (
                "\n  additional-check:\n    runs-on: ubuntu-latest\n"
                "    steps:\n      - run: scripts/test-ui.sh\n"
            ),
            "workflow trigger": original.replace("ready_for_review]", "labeled]"),
        }
        for name, content in cases.items():
            with self.subTest(name=name):
                self.assertNotEqual(content, original)
                self.write(MODULE.UI_WORKFLOW, content)
                base, paths = MODULE.changed_files(self.root, "HEAD")
                selection_only = MODULE.workflow_execution_unchanged(self.root, base)
                plan = MODULE.make_plan(paths, ROOT, workflow_selection_only=selection_only)
                self.assertEqual(
                    {name: scope["mode"] for name, scope in plan["platforms"].items()},
                    {"ios": "full", "watch": "full"},
                )

    def test_multiline_job_condition_is_retained_in_the_comparison(self):
        original = (
            "jobs:\n"
            "  ios-ui-tests:\n    if: >-\n      always()\n    runs-on: macos-latest\n"
            "  watch-ui-tests:\n    runs-on: macos-latest\n"
        )
        self.write(MODULE.UI_WORKFLOW, original)
        self.git("add", MODULE.UI_WORKFLOW)
        self.git("commit", "-m", "workflow baseline")
        self.write(MODULE.UI_WORKFLOW, original.replace("if: >-", "if: |-"))
        self.assertFalse(MODULE.workflow_execution_unchanged(self.root, "HEAD"))


if __name__ == "__main__":
    unittest.main()
