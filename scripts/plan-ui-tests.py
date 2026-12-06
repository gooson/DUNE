#!/usr/bin/env python3
"""Recommend a conservative UI gate; print evidence and argv, never execute tests."""

import argparse
import json
from pathlib import Path
import re
import subprocess
import sys


FEATURE_SUITES = {
    "Activity": ["ActivitySmokeTests", "ActivityExerciseRegressionTests",
                 "ActivityExercisePickerRegressionTests", "ActivityMuscleMapRegressionTests",
                 "FatigueCalculationRegressionTests", "PRSparklineTapTests",
                 "ChartInteractionRegressionUITests"],
    "Exercise": ["ActivitySmokeTests", "ActivityExerciseRegressionTests",
                 "ActivityExercisePickerRegressionTests", "ActivityMuscleMapRegressionTests"],
    "Dashboard": ["DashboardSmokeTests", "TodaySettingsRegressionTests",
                  "TodaySettingsEmptyStateRegressionTests", "CloudSyncConsentRegressionTests",
                  "LaunchExperienceSmokeTests", "ChartInteractionRegressionUITests"],
    "Settings": ["SettingsSmokeTests", "TodaySettingsRegressionTests",
                 "CloudSyncConsentRegressionTests", "LaunchExperienceSmokeTests"],
    "Life": ["LifeSmokeTests", "LifeSeededSmokeTests", "HabitManagementSmokeTests",
             "LifeRegressionTests"],
    "Wellness": ["WellnessSmokeTests", "WellnessRegressionTests",
                 "ChartInteractionRegressionUITests"],
    "Sleep": ["SleepDetailSmokeTests", "WellnessSmokeTests", "WellnessRegressionTests",
              "TodaySettingsRegressionTests", "ChartInteractionRegressionUITests"],
}
UI_GATE_TOOLING = {"scripts/test-ui.sh", "scripts/plan-ui-tests.py",
                   "scripts/lib/verify-ui-test-log.py", "scripts/tests/test_ui_test_runner.py",
                   "scripts/tests/test_plan_ui_tests.py", "scripts/test-watch-ui.sh",
                   "scripts/lib/test-log-summary.py", "scripts/tests/test_test_log_summary.py"}
CODEX_TOOLING = {"scripts/codex-context.py", "scripts/codex-pipeline.py", "scripts/codex-check.py",
                 "scripts/check-codex-claude-parity.py", "scripts/tests/test_codex_context.py",
                 "scripts/tests/test_codex_pipeline.py", "scripts/tests/test-codex-check.py"}
UI_WORKFLOW = ".github/workflows/test-ui.yml"
DOC_FILES = {"AGENTS.md", "CLAUDE.md", "README.md", "CHANGELOG.md"}
LEVEL = {"skip": 0, "targeted": 1, "full": 2}


def git(root: Path, *args: str) -> bytes:
    return subprocess.check_output(["git", "-C", str(root), *args], stderr=subprocess.PIPE)


def changed_files(root: Path, base: str, *, head: str = "HEAD") -> tuple[str, list[str]]:
    merge_base = git(root, "merge-base", base, head).decode().strip()
    # Separate diffs preserve changes that cancel out across Git states.
    # Disable rename detection so both the deleted and added paths participate.
    diff = ("diff", "--name-only", "--no-renames", "-z")
    committed = git(root, *diff, merge_base, head, "--")
    staged = git(root, *diff, "--cached", head, "--")
    unstaged = git(root, *diff, "--")
    untracked = git(root, "ls-files", "--others", "--exclude-standard", "-z")
    paths = (committed + staged + unstaged + untracked).split(b"\0")
    return merge_base, sorted({path.decode("utf-8", "surrogateescape") for path in paths if path})


def is_document(path: str) -> bool:
    return path in DOC_FILES or (
        path.endswith(".md") and path.startswith(("docs/", "todos/", ".codex/", ".claude/"))
    )


def known_classes(root: Path) -> set[str]:
    classes = set()
    for source in (root / "DUNEUITests").rglob("*.swift"):
        classes.update(re.findall(r"\bclass\s+(\w+)\s*:", source.read_text()))
    return classes


def workflow_execution_unchanged(root: Path, base: str, *, head: str = "HEAD") -> bool:
    """Allow only recognized job-selection edits across the entire workflow."""
    def execution_workflow(text: str):
        for name in ("ios-ui-tests", "watch-ui-tests"):
            job = re.search(r"^  " + name + r":\n(.*?)(?=^ {0,2}\S|\Z)", text, re.M | re.S)
            if not job:
                return None
            # Preserve multiline YAML and everything outside these job-level keys.
            single_line_selection = (
                r"^    (?:if|needs): +[^\s>|&*!][^\n]*\n"
                r"(?=(?:[ \t]*\n)*(?:^ {0,4}\S|\Z))"
            )
            body = re.sub(single_line_selection, "", job[1], flags=re.M)
            text = text[:job.start(1)] + body + text[job.end(1):]
        return text

    try:
        before = execution_workflow(git(root, "show", f"{base}:{UI_WORKFLOW}").decode())
        if before is None:
            return False
        # The exception must cover every state inspected by changed_files.
        versions = (
            git(root, "show", f"{head}:{UI_WORKFLOW}").decode(),
            git(root, "show", f":{UI_WORKFLOW}").decode(),
            (root / UI_WORKFLOW).read_text(),
        )
        return all(execution_workflow(version) == before for version in versions)
    except (OSError, UnicodeError, subprocess.CalledProcessError):
        return False


def make_plan(paths: list[str], root: Path, *, workflow_selection_only: bool = False) -> dict:
    platforms = {name: {"mode": "skip", "selectors": []} for name in ("ios", "watch")}
    reasons = []
    additional = set()
    classes = None

    def require(platform: str, mode: str, selectors: list[str] = ()) -> None:
        entry = platforms[platform]
        if LEVEL[mode] > LEVEL[entry["mode"]]:
            entry["mode"] = mode
        entry["selectors"] = sorted(set(entry["selectors"]) | set(selectors))

    for path in sorted(set(paths)):
        reason = ""
        if is_document(path):
            reason = "documentation: no app runtime change"
        elif path.startswith(("DUNETests/", "DUNEWatchTests/")) and path.endswith(".swift"):
            reason = "unit test source only: run the affected unit tests"
        elif path in UI_GATE_TOOLING or (path == UI_WORKFLOW and workflow_selection_only):
            reason = "UI gate tooling: contract tests and diff review; no automatic app UI run"
            additional.add("Run UI gate Python contract tests, bash -n and selection dry-runs.")
            additional.add("Review tooling diff: launch/install/seed/device/CI execution changes need affected integration tests; uncertain app impact needs full.")
        elif path in CODEX_TOOLING:
            reason = "Codex verification tooling: Python contracts and diff review; no app runtime change"
            additional.add("Run Codex tooling contract tests and parity check; inspect evidence/retry safety.")
            additional.add("Tooling classification is provisional: if commands change app launch/install/seed/device/CI execution, run affected integration tests.")
        elif path.startswith(("DUNEWatch/", "DUNEWatchUITests/")):
            require("watch", "full")
            reason = "watch app/test change: separate watch full gate"
            if path.startswith("DUNEWatch/"):
                require("ios", "full")
                reason += "; verify companion app integration"
        elif path.startswith("DUNEUITests/"):
            require("ios", "full")
            reason = "UI tests/helpers/plans changed: validate the complete iOS test contract"
        elif path.startswith("DUNE/Presentation/"):
            feature = path.split("/")[2]
            suites = FEATURE_SUITES.get(feature, [])
            mapped_swift = path.endswith(".swift") and bool(suites)
            if mapped_swift and classes is None:
                classes = known_classes(root)
            if mapped_swift and set(suites).issubset(classes):
                require("ios", "targeted", [f"DUNEUITests/{s}" for s in suites])
                reason = f"{feature} feature: related suites plus smoke; consumer review required"
            else:
                require("ios", "full")
                require("watch", "full")
                reason = "shared/unmapped presentation or missing suite: conservative full fallback"
                if feature in ("Vision", "Immersive"):
                    additional.add("visionOS: inspect target membership and run its build/tests")
        else:
            require("ios", "full")
            require("watch", "full")
            reason = "shared, configuration, data/domain, tooling or unknown change: full fallback"
            if path.startswith(("DUNEVision/", "DUNEWidget/", "Shared/", "DUNE/Domain/")):
                additional.add("widget/visionOS: inspect target membership and validate affected targets")
        # JSON consumers need Unicode scalars, but distinct Git paths must stay distinguishable.
        path_bytes = path.encode("utf-8", "surrogateescape")
        display_path = path_bytes.decode("utf-8", "backslashreplace")
        change = {"path": display_path, "reason": reason}
        if display_path != path:
            change["path_bytes_hex"] = path_bytes.hex()
        reasons.append(change)

    commands = []
    for platform, entry in platforms.items():
        if entry["mode"] == "full":
            entry["selectors"] = []
        if entry["mode"] == "skip":
            continue
        command = ["scripts/test-ui.sh" if platform == "ios" else "scripts/test-watch-ui.sh"]
        if entry["mode"] == "targeted":
            command += ["--smoke"]
            for selector in entry["selectors"]:
                command += ["--only-testing", selector]
        commands.append({"platform": platform, "argv": command})
    return {
        "schema_version": 1,
        "status": "planned-not-executed",
        "platforms": platforms,
        "changes": reasons,
        "commands": commands,
        "additional_validation": sorted(additional),
        "review_required": [
            "Confirm changed symbols have no consumers outside the selected features; otherwise use full.",
            "Confirm new behavior has tests; selection does not establish coverage.",
            "Preserve seeded gesture/layout and device-specific validation requirements.",
            "Full plans exclude manual HealthKit permission tests; permission changes need device evidence.",
            "Record passed tests and skipped tests; no execution or zero tests is not a passed gate.",
        ],
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--base", default="main", help="Base ref used to compute merge-base with HEAD")
    args = parser.parse_args()
    root = Path(__file__).resolve().parent.parent
    try:
        head = git(root, "rev-parse", "HEAD").decode().strip()
        merge_base, paths = changed_files(root, args.base, head=head)
        plan = make_plan(paths, root, workflow_selection_only=(
            UI_WORKFLOW in paths and workflow_execution_unchanged(root, merge_base, head=head)))
        if git(root, "rev-parse", "HEAD").decode().strip() != head:
            raise ValueError("HEAD changed during planning. Run the planner again.")
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        print(f"UI gate planning failed: {error}", file=sys.stderr)
        return 1
    plan.update({"base": args.base, "merge_base": merge_base, "head": head})
    print(json.dumps(plan, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())
