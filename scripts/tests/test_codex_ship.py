import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]
SHIP = ROOT / "scripts/codex-ship.py"
PIPELINE = ROOT / "scripts/codex-pipeline.py"
BRANCH = "codex/recovery"


class ShipTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.primary = Path(self.temporary.name).resolve() / "main"
        self.primary.mkdir()
        self.git(self.primary, "init", "-b", "main")
        self.git(self.primary, "config", "user.email", "test@example.invalid")
        self.git(self.primary, "config", "user.name", "Test")
        (self.primary / ".gitignore").write_text(".codex-checks/\n")
        (self.primary / "file").write_text("base\n")
        self.git(self.primary, "add", ".")
        self.git(self.primary, "commit", "-m", "base")
        self.base = self.git(self.primary, "rev-parse", "HEAD")
        self.git(self.primary, "remote", "add", "origin", "git@github.com:gooson/DUNE.git")
        self.linked = Path(self.temporary.name).resolve() / "linked"
        self.git(self.primary, "worktree", "add", "-b", BRANCH, str(self.linked))
        (self.linked / "file").write_text("change\n")
        self.git(self.linked, "commit", "-am", "change")
        self.head = self.git(self.linked, "rev-parse", "HEAD")

    def git(self, root, *args):
        return subprocess.run(["git", *args], cwd=root, check=True, capture_output=True,
                              text=True).stdout.strip()

    def command(self, *args, root=None, data=None, ok=True, chat="test-chat"):
        result = subprocess.run([sys.executable, "-B", str(SHIP), *args, "--branch", BRANCH],
                                cwd=root or self.linked, input=json.dumps(data) if data is not None else None,
                                text=True, capture_output=True, env=dict(os.environ, CODEX_THREAD_ID=chat))
        if ok:
            self.assertEqual(result.returncode, 0, result.stderr)
            return json.loads(result.stdout)
        self.assertEqual(result.returncode, 2, result.stderr)
        return result.stderr

    def begin(self, *additional):
        return self.command("begin", "--local-phase", "Work/contract", *additional)

    def validate(self):
        for args in (
            ["run", "tooling", "--context", "contract", "--scope", "fixture", "--", sys.executable, "-c", "print('ok')"],
            ["phase", "Work/contract", "passed", "--evidence", "tooling"],
        ):
            result = subprocess.run([sys.executable, "-B", str(PIPELINE), *args], cwd=self.linked,
                                    capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stderr)

    def snapshot(self, *, pr=True, remote=True, state="open", required=None, checks=(), merge=None):
        return {"repository": "gooson/DUNE", "branch": BRANCH,
                "base_head": self.base, "remote_head": self.head if remote else None,
                "pr": {"number": 123, "head_repository": "gooson/DUNE", "base_repository": "gooson/DUNE",
                       "head": BRANCH, "base": "main", "head_sha": self.head, "base_sha": self.base,
                       "state": state, "draft": False, "mergeable": True, "merge_sha": merge} if pr else None,
                "required_checks": required, "checks_complete": True,
                "checks": [{"name": name, "sha": self.head, "result": value} for name, value in checks]}

    def observe(self, snapshot, **kwargs):
        return self.command("observe", data=snapshot, **kwargs)

    def mark(self, step, status="done", **kwargs):
        return self.command("finalize", "--pr", "123", "--head", self.head, "--step", step,
                            "--status", status, "--reason", "observed fixture", **kwargs)

    def attach(self):
        self.observe(self.snapshot(required=[]))
        self.mark("attachment")

    def test_resume_from_push_pr_attachment_and_validation(self):
        self.begin()
        self.assertEqual(self.observe(self.snapshot(pr=False, remote=False))["decision"], "push")
        self.assertEqual(self.observe(self.snapshot(pr=False))["decision"], "create_pr")
        self.assertEqual(self.observe(self.snapshot(required=[]))["decision"], "attach_pr")
        self.mark("attachment")
        self.assertEqual(self.observe(self.snapshot(required=[]))["decision"], "validate_local")
        self.validate()
        self.assertEqual(self.observe(self.snapshot(required=[], checks=[("CI", "pending")]))["decision"], "merge_candidate")
        report = self.command("report")
        self.assertEqual(report["history_count"], 7)
        self.assertIn("refresh remote state", report["notice"])

    def test_requires_known_checks_current_evidence_and_exact_results(self):
        self.begin("--optional-ci", "local", "--require-check", "User CI")
        self.validate()
        self.attach()
        self.assertEqual(self.observe(self.snapshot())["decision"], "observe")
        self.assertEqual(self.observe(self.snapshot(required=["Required CI"], checks=[("User CI", "pass")]))["decision"], "wait_checks")
        self.assertEqual(self.observe(self.snapshot(required=["Required CI"], checks=[("User CI", "pass"), ("Required CI", "pass"), ("Optional", "fail")]))["decision"], "investigate")
        self.assertEqual(self.observe(self.snapshot(required=[], checks=[("User CI", "pass"), ("Optional", "unknown")]))["decision"], "investigate")
        self.assertEqual(self.observe(self.snapshot(required=[], checks=[("User CI", "pass"), ("Optional", "infrastructure")]))["decision"], "merge_candidate")
        (self.linked / "file").write_text("changed again\n")
        self.assertEqual(self.observe(self.snapshot(required=[], checks=[("User CI", "pass")]))["decision"], "validate_local")

    def test_required_duplicate_check_and_user_skip_not_accepted(self):
        self.begin("--optional-ci", "local", "--require-check", "User CI")
        self.validate()
        self.attach()
        self.assertEqual(self.observe(self.snapshot(required=["Check"], checks=[("User CI", "pass"), ("Check", "pass"), ("Check", "pending")]))["decision"], "wait_checks")
        self.assertEqual(self.observe(self.snapshot(required=["Check"], checks=[("User CI", "accepted_skip"), ("Check", "pass")]))["decision"], "wait_checks")
        self.assertEqual(self.observe(self.snapshot(required=["Check"], checks=[("User CI", "pass"), ("Check", "accepted_skip")]))["decision"], "merge_candidate")

    def test_wrong_head_fork_and_unknown_inventory_rejected(self):
        self.begin()
        wrong = self.snapshot(required=[])
        wrong["pr"]["head_sha"] = self.base
        self.assertIn("mismatch", self.observe(wrong, ok=False))
        wrong = self.snapshot(required=[])
        wrong["pr"]["head_repository"] = "other/DUNE"
        self.assertIn("mismatch", self.observe(wrong, ok=False))
        wrong = self.snapshot(required=[], checks=[("CI", "pass")])
        wrong["checks"][0]["sha"] = self.base
        self.assertIn("stale", self.observe(wrong, ok=False))
        self.assertEqual(self.command("report")["history_count"], 1)

    def test_remote_merge_and_dirty_primary_survive_worktree_deletion(self):
        self.begin()
        self.attach()
        self.git(self.primary, "merge", "--no-ff", BRANCH, "-m", "merge fixture")
        merged = self.git(self.primary, "rev-parse", "HEAD")
        (self.primary / "user-edits").write_text("preserve\n")
        self.git(self.primary, "update-ref", "refs/remotes/origin/main", merged)
        self.assertEqual(self.observe(self.snapshot(state="merged", merge=merged, remote=False))["decision"], "merged")
        self.mark("main-sync", "deferred", root=self.primary)
        self.assertTrue(self.command("cleanup-check", root=self.primary)["worktree_present"])
        (self.linked / "untracked").write_text("keep")
        self.assertIn("dirty", self.command("cleanup-check", root=self.primary, ok=False))
        (self.linked / "untracked").unlink()
        self.assertIn("still present", self.mark("worktree", root=self.primary, ok=False))
        self.git(self.primary, "worktree", "remove", str(self.linked))
        self.mark("worktree", root=self.primary)
        self.assertFalse(self.command("cleanup-check", root=self.primary)["worktree_present"])
        self.assertIn("fresh remote", self.mark("remote-branch", root=self.primary, ok=False))
        self.command("finalize", "--pr", "123", "--head", self.head, "--step", "remote-branch",
                     "--status", "done", "--reason", "fresh readback", "--input", "-", root=self.primary,
                     data=self.snapshot(state="merged", merge=merged, remote=False))
        report = self.command("report", root=self.primary)
        self.assertEqual(report["last_observation"]["decision"], "merged")
        self.assertEqual(report["finalization"]["main-sync"], "deferred")
        self.assertEqual(report["finalization"]["worktree"], "done")
        self.assertEqual((self.primary / "user-edits").read_text(), "preserve\n")
        self.assertIn("known PR", self.observe(self.snapshot(pr=False, remote=False), root=self.primary, ok=False))

    def test_regen_plan_uses_only_the_confirmed_merge(self):
        self.begin()
        self.attach()
        self.assertIn("not confirmed", self.command("regen-plan", ok=False))
        for name in ("docs/plan.md", "scripts/lib/watch-simulator-preflight.py", ".codex/skill-compat.md"):
            path = self.linked / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text("change")
        self.git(self.linked, "add", ".")
        self.git(self.linked, "commit", "-m", "tooling")
        self.head = self.git(self.linked, "rev-parse", "HEAD")
        self.begin()
        self.git(self.primary, "merge", "--no-ff", BRANCH, "-m", "merge tooling")
        merged = self.git(self.primary, "rev-parse", "HEAD")
        self.observe(self.snapshot(state="merged", merge=merged))
        (self.primary / "DUNE").mkdir()
        (self.primary / "DUNE/project.yml").write_text("later change")
        self.git(self.primary, "add", ".")
        self.git(self.primary, "commit", "-m", "later project update")
        plan = self.command("regen-plan", root=self.primary)
        self.assertEqual(plan["decision"], "skip")
        self.assertEqual(plan["changed_count"], 4)
        self.assertEqual(plan["project_inputs"], [])
        self.mark("project-regen", "skipped", root=self.primary)

    def test_regen_plan_includes_project_inputs(self):
        paths = ["DUNE/project.yml", "DUNE/DUNE.xcodeproj/project.pbxproj",
                 "Shared/Resources/Asset.png", "DUNEWatch/Watch.swift",
                 "DUNETests/Tests.swift", "scripts/lib/regen-project.sh"]
        for name in paths:
            path = self.linked / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(name)
        self.git(self.linked, "add", ".")
        self.git(self.linked, "commit", "-m", "project changes")
        self.head = self.git(self.linked, "rev-parse", "HEAD")
        self.begin()
        self.git(self.primary, "merge", "--no-ff", BRANCH, "-m", "merge project")
        merged = self.git(self.primary, "rev-parse", "HEAD")
        self.observe(self.snapshot(state="merged", merge=merged))
        plan = self.command("regen-plan", root=self.primary)
        self.assertEqual(plan["decision"], "regenerate")
        self.assertCountEqual(plan["project_inputs"], paths)
        self.assertIn("cannot be skipped", self.mark("project-regen", "skipped", ok=False))

    def test_regen_plan_detects_renames_out_of_a_target(self):
        (self.primary / "DUNEWatch").mkdir()
        (self.primary / "DUNEWatch/Watch.swift").write_text("fixture")
        self.git(self.primary, "add", ".")
        self.git(self.primary, "commit", "-m", "add Watch source on main")
        self.git(self.linked, "merge", "main", "-m", "sync main")
        self.git(self.linked, "mv", "DUNEWatch/Watch.swift", "Watch.swift")
        self.git(self.linked, "commit", "-m", "move out of target")
        self.head = self.git(self.linked, "rev-parse", "HEAD")
        self.begin()
        self.git(self.primary, "merge", "--no-ff", BRANCH, "-m", "merge move")
        merged = self.git(self.primary, "rev-parse", "HEAD")
        self.observe(self.snapshot(state="merged", merge=merged))
        self.assertEqual(self.command("regen-plan")["project_inputs"], ["DUNEWatch/Watch.swift"])

    def test_completed_shipment_can_reuse_branch_without_old_pr_identity(self):
        self.begin()
        self.attach()
        self.git(self.primary, "merge", "--no-ff", BRANCH, "-m", "merge fixture")
        merged = self.git(self.primary, "rev-parse", "HEAD")
        self.observe(self.snapshot(state="merged", merge=merged, remote=False))
        self.mark("main-sync", root=self.primary)
        self.mark("project-regen", "skipped", root=self.primary)
        self.mark("owned-resources", root=self.primary)
        self.git(self.primary, "worktree", "remove", str(self.linked))
        self.mark("worktree", root=self.primary)
        self.git(self.primary, "branch", "-d", BRANCH)
        self.mark("local-branch", root=self.primary)
        self.command("finalize", "--pr", "123", "--head", self.head, "--step", "remote-branch",
                     "--status", "done", "--reason", "fresh readback", "--input", "-", root=self.primary,
                     data=self.snapshot(state="merged", merge=merged, remote=False))
        self.assertEqual(self.command("report", root=self.primary)["outstanding"], [])
        self.observe(self.snapshot(state="merged", merge=merged), root=self.primary)
        self.assertIn("remote-branch", self.command("report", root=self.primary)["outstanding"])
        self.command("finalize", "--pr", "123", "--head", self.head, "--step", "remote-branch",
                     "--status", "done", "--reason", "fresh readback", "--input", "-", root=self.primary,
                     data=self.snapshot(state="merged", merge=merged, remote=False))
        self.git(self.primary, "worktree", "add", "-b", BRANCH, str(self.linked))
        self.git(self.linked, "commit", "--allow-empty", "-m", "new shipment")
        self.head = self.git(self.linked, "rev-parse", "HEAD")
        contract = self.begin()
        self.assertGreater(contract["shipment"], 1)
        new_pr = self.snapshot(required=[])
        new_pr["pr"]["number"] = 124
        self.assertEqual(self.observe(new_pr)["decision"], "attach_pr")

    def test_new_head_preserves_prior_contract_and_invalidates_receipts(self):
        self.begin()
        self.validate()
        self.attach()
        self.assertEqual(self.observe(self.snapshot(required=[]))["decision"], "merge_candidate")
        old_head = self.head
        self.git(self.linked, "commit", "--allow-empty", "-m", "new revision")
        self.head = self.git(self.linked, "rev-parse", "HEAD")
        self.begin()
        self.assertEqual(self.observe(self.snapshot(required=[]))["decision"], "validate_local")
        history = self.command("report", "--history")["history"]
        self.assertIn(old_head, {event["head"] for event in history})
        self.assertIn(self.head, {event["head"] for event in history})

    def test_ledger_rejects_corruption_and_symlinks(self):
        self.begin()
        ledger = next((self.primary / ".git/dune-ship").iterdir())
        receipt = ledger / "00000001.json"
        original = receipt.read_text()
        receipt.write_text("{}")
        self.assertIn("inconsistent", self.command("report", ok=False))
        receipt.write_text(original)
        receipt.rename(ledger / "backup")
        receipt.symlink_to(ledger / "backup")
        self.assertIn("symlink", self.command("report", ok=False))

    def test_changed_same_head_contract_and_other_chat_require_fresh_observation(self):
        self.begin("--optional-ci", "local")
        self.validate()
        self.attach()
        self.assertEqual(self.observe(self.snapshot(required=[]))["decision"], "merge_candidate")
        self.assertEqual(self.observe(self.snapshot(required=[]), chat="new-chat")["decision"], "attach_pr")
        self.begin("--optional-ci", "local", "--require-check", "Additional CI", "--reason", "User changed condition")
        self.assertIsNone(self.command("report")["last_observation"])
        self.assertEqual(self.observe(self.snapshot(required=[]))["decision"], "wait_checks")

    def test_busy_ledger_never_overwrites_history(self):
        import fcntl
        self.begin()
        ledger = next((self.primary / ".git/dune-ship").iterdir())
        with (ledger / "ledger.lock").open("a+b") as handle:
            fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
            self.command("report", ok=False)
        self.assertEqual(self.command("report")["history_count"], 1)

    def test_selected_wait_policy_and_blocked_draft(self):
        self.begin("--optional-ci", "wait")
        self.validate()
        self.attach()
        self.assertEqual(self.observe(self.snapshot(required=[], checks=[("Optional", "pending")]))["decision"], "wait_checks")
        snapshot = self.snapshot(required=[])
        snapshot["pr"]["draft"] = True
        self.assertEqual(self.observe(snapshot)["decision"], "ready_pr")
        snapshot["pr"]["draft"] = False
        snapshot["base_head"] = self.head
        self.assertEqual(self.observe(snapshot)["decision"], "observe")
        snapshot["pr"]["mergeable"] = None
        self.assertEqual(self.observe(snapshot)["decision"], "blocked")


if __name__ == "__main__":
    unittest.main()
