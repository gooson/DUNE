"""Contract checks for the opt-in live AI evaluation wrapper."""

import json
import os
from pathlib import Path
import shlex
import shutil
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]
RUNNER = ROOT / "scripts" / "evaluate-ai-features.sh"
PROJECT = ROOT / "DUNE" / "project.yml"
TESTS = ROOT / "DUNETests" / "AIFeatureEvaluationTests.swift"


class AIEvaluationRunnerTests(unittest.TestCase):
    def dry_run(self, *arguments: str) -> list[str]:
        environment = os.environ.copy()
        environment["DAILVE_AI_EVALUATION_LOG_FILE"] = ".xcodebuild/ai-evaluation-contract.log"
        completed = subprocess.run(
            ["bash", str(RUNNER), "--dry-run", *arguments],
            cwd=ROOT,
            env=environment,
            capture_output=True,
            text=True,
            check=True,
        )
        self.assertTrue(completed.stdout.startswith("DRY_RUN_COMMAND="))
        return shlex.split(completed.stdout.split("=", 1)[1])

    def test_live_command_uses_dedicated_scheme_and_exact_suite(self) -> None:
        command = self.dry_run()
        self.assertEqual(command[0], str(ROOT / "scripts" / "test-unit.sh"))
        self.assertEqual(command[command.index("--ios-scheme") + 1], "DUNEAIEvaluations")
        self.assertEqual(command[command.index("--only-testing") + 1], "DUNETests/AIFeatureEvaluationTests")
        self.assertEqual(command[command.index("--log-file") + 1], ".xcodebuild/ai-evaluation-contract.log")
        self.assertIn("--ios-only", command)
        self.assertIn("--result-bundle-path", command)
        self.assertNotIn("--no-regen", command)

    def test_no_regen_is_forwarded_without_changing_selector(self) -> None:
        command = self.dry_run("--no-regen")
        self.assertIn("--no-regen", command)
        self.assertEqual(command[command.index("--only-testing") + 1], "DUNETests/AIFeatureEvaluationTests")

    def test_live_opt_in_is_only_in_dedicated_scheme(self) -> None:
        project = PROJECT.read_text()
        unit_scheme = project.split("  DUNETests:\n", 1)[1].split("  DUNEAIEvaluations:\n", 1)[0]
        live_scheme = project.split("  DUNEAIEvaluations:\n", 1)[1].split("  DUNEWatch:\n", 1)[0]
        self.assertNotIn("DUNE_RUN_LIVE_AI_EVALUATIONS", unit_scheme)
        self.assertIn('DUNE_RUN_LIVE_AI_EVALUATIONS: "1"', live_scheme)
        source = TESTS.read_text()
        self.assertEqual(source.count(".enabled(if: Self.liveEvaluationsEnabled)"), 2)
        self.assertIn('environment["DUNE_RUN_LIVE_AI_EVALUATIONS"] == "1"', source)


class AIEvaluationArtifactTests(unittest.TestCase):
    def setUp(self) -> None:
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        scripts = self.root / "scripts"
        (scripts / "lib").mkdir(parents=True)
        shutil.copy2(RUNNER, scripts)
        for name in ("command-deadline.py", "verify-ai-evaluation-result.py"):
            shutil.copy2(ROOT / "scripts" / "lib" / name, scripts / "lib")
        (scripts / "lib" / "simulator-test-lock.py").write_text(
            'import os\nraise SystemExit(int(os.environ["FIXTURE_LOCK_EXIT"]))\n'
        )
        self.write_executable(
            scripts / "test-unit.sh",
            'if [[ "$FIXTURE_TEST_EXIT" != 0 ]]; then exit "$FIXTURE_TEST_EXIT"; fi\n'
            'printf "current test log\\n" > "$DAILVE_AI_EVALUATION_LOG_FILE"\n',
        )
        fake_bin = self.root / "bin"
        fake_bin.mkdir()
        self.write_executable(
            fake_bin / "xcrun",
            'cat "$FIXTURE_EXPORTED_JSON"\n'
            'if [[ -e "$DAILVE_AI_EVALUATION_LOG_FILE.result.json" ]]; then\n'
            '    touch "$FIXTURE_EARLY_PUBLICATION"\n'
            'fi\n'
            'exit "$FIXTURE_EXPORT_EXIT"\n',
        )
        self.log = self.root / "evaluation logs" / "live.log"
        self.log.parent.mkdir()
        self.log.write_text("failed metric: previous run\n")
        self.result = self.log.with_suffix(".log.result.json")
        self.result.write_text('{"previousRun":"Passed"}\n')
        self.export = self.root / "export.json"
        self.early_publication = self.root / "early-publication"
        self.environment = {
            **os.environ,
            "PATH": f"{fake_bin}{os.pathsep}{os.environ['PATH']}",
            "DUNE_SIM_TEST_LOCK_FD": "0",
            "DAILVE_AI_EVALUATION_LOG_FILE": str(self.log),
            "FIXTURE_LOCK_EXIT": "0",
            "FIXTURE_TEST_EXIT": "0",
            "FIXTURE_EXPORT_EXIT": "0",
            "FIXTURE_EXPORTED_JSON": str(self.export),
            "FIXTURE_EARLY_PUBLICATION": str(self.early_publication),
        }
        self.environment.pop("DUNE_SIM_TEST_WORKTREE_LOCK_FD", None)

    def write_executable(self, path: Path, body: str) -> None:
        path.write_text("#!/bin/bash\nset -euo pipefail\n" + body)
        path.chmod(0o755)

    def run_evaluation(self, *arguments: str, **environment: str) -> subprocess.CompletedProcess:
        return subprocess.run(
            ["bash", "scripts/evaluate-ai-features.sh", *arguments],
            cwd=self.root,
            env={**self.environment, **environment},
            stdin=subprocess.DEVNULL,
            capture_output=True,
            text=True,
            timeout=10,
        )

    def test_test_command_failure_discards_previous_evidence(self) -> None:
        completed = self.run_evaluation(FIXTURE_TEST_EXIT="65")
        self.assertEqual(completed.returncode, 65, completed.stderr)
        self.assertFalse(self.result.exists())
        self.assertEqual(self.log.read_text(), "")
        self.assertNotIn("previous run", completed.stdout)

    def test_failed_export_leaves_no_partial_result(self) -> None:
        self.export.write_text('{"testNodes":')
        completed = self.run_evaluation(FIXTURE_EXPORT_EXIT="1")
        self.assertEqual(completed.returncode, 2, completed.stderr)
        self.assertIn("could not be inspected", completed.stderr)
        self.assertEqual(self.log.read_text(), "current test log\n")
        self.assertEqual(list(self.log.parent.iterdir()), [self.log])

    def test_completed_export_is_published_for_success_and_failed_evaluation(self) -> None:
        for model_status, exit_code in (("Passed", 0), ("Skipped", 2)):
            with self.subTest(model_status=model_status):
                nodes = [
                    {"nodeType": "Test Case", "nodeIdentifier": identifier, "result": status}
                    for identifier, status in (
                        ("AIFeatureEvaluationTests/evaluatesHealthDataQA()", "Passed"),
                        ("AIFeatureEvaluationTests/evaluatesWorkoutTemplateGeneration()", model_status),
                    )
                ]
                self.export.write_text(json.dumps({"testNodes": nodes}))
                completed = self.run_evaluation()
                self.assertEqual(completed.returncode, exit_code, completed.stderr)
                self.assertEqual(self.result.read_text(), self.export.read_text())
                self.assertFalse(self.early_publication.exists())

    def test_malformed_export_fails_and_remains_available_for_diagnosis(self) -> None:
        nodes = [
            {"nodeType": "Test Case", "nodeIdentifier": identifier, "result": "Passed"}
            for identifier in (
                "AIFeatureEvaluationTests/evaluatesHealthDataQA()",
                "AIFeatureEvaluationTests/evaluatesWorkoutTemplateGeneration()",
            )
        ]
        self.export.write_text(json.dumps({"testNodes": [*nodes, {"children": {}}]}))

        completed = self.run_evaluation()

        self.assertEqual(completed.returncode, 2, completed.stderr)
        self.assertIn("testNodes[2].children", completed.stderr)
        self.assertIn("evaluation is incomplete", completed.stderr)
        self.assertNotIn("evaluation passed", completed.stdout)
        self.assertEqual(self.result.read_text(), self.export.read_text())
        self.assertFalse(self.early_publication.exists())

    def test_dry_run_and_lock_failure_preserve_existing_artifacts(self) -> None:
        self.assertEqual(self.run_evaluation("--dry-run").returncode, 0)
        self.assertEqual(self.run_evaluation(FIXTURE_LOCK_EXIT="2").returncode, 2)
        self.assertEqual(self.result.read_text(), '{"previousRun":"Passed"}\n')
        self.assertEqual(self.log.read_text(), "failed metric: previous run\n")


if __name__ == "__main__":
    unittest.main()
