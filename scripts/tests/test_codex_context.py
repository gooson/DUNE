"""Exercise snapshot scope and stale detection using real isolated Git repositories."""

import errno
import importlib.util
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest import mock


HELPER = Path(__file__).resolve().parents[1] / "codex-context.py"

spec = importlib.util.spec_from_file_location("codex_context", HELPER)
context_helper = importlib.util.module_from_spec(spec)
spec.loader.exec_module(context_helper)


class ContextTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.git("init", "-q")
        (self.root / "original.txt").write_text("original\n")
        self.git("add", ".")
        self.commit()
        self.base = self.git("rev-parse", "HEAD").stdout.strip()

    def git(self, *args):
        return subprocess.run(["git", *args], cwd=self.root, check=True,
                              capture_output=True, text=True)

    def commit(self):
        self.git("-c", "user.name=Test", "-c", "user.email=test@example.com",
                 "commit", "-qm", "fixture")

    def run_helper(self, *args):
        return subprocess.run([sys.executable, str(HELPER), *args], cwd=self.root,
                              capture_output=True, text=True)

    def snapshot(self, base=None):
        result = self.run_helper("snapshot", "--base", base or self.base)
        self.assertEqual(result.returncode, 0, result.stderr)
        directory = Path(json.loads(result.stdout)["snapshot"])
        self.addCleanup(shutil.rmtree, directory)
        return directory, json.loads((directory / "manifest.json").read_text())

    def test_branch_index_worktree_and_untracked_scope(self):
        self.git("mv", "original.txt", "renamed space.txt")
        self.commit()
        (self.root / "renamed space.txt").write_text("staged content\n")
        self.git("add", ".")
        (self.root / "renamed space.txt").write_text("working content\n")
        (self.root / "new\nfile.txt").write_text("new\n")
        directory, manifest = self.snapshot()
        self.assertEqual(manifest["paths"], ["original.txt", "renamed space.txt"])
        self.assertEqual(manifest["untracked_read_separately"], ["new\nfile.txt"])
        self.assertIn("staged content", (directory / "staged.patch").read_text())
        self.assertIn("working content", (directory / "unstaged.patch").read_text())
        self.assertEqual(self.run_helper("check", str(directory)).returncode, 0)
        (self.root / "new\nfile.txt").write_text("changed\n")
        self.assertNotEqual(self.run_helper("check", str(directory)).returncode, 0)

    def test_staged_change_reverted_in_worktree_is_not_lost(self):
        (self.root / "original.txt").write_text("index only\n")
        self.git("add", ".")
        (self.root / "original.txt").write_text("original\n")
        _, manifest = self.snapshot()
        self.assertIn("original.txt", manifest["paths"])

    def test_missing_manifest_paths_are_rejected(self):
        (self.root / "original.txt").write_text("staged content\n")
        self.git("add", "original.txt")
        (self.root / "original.txt").write_text("original\n")
        (self.root / "untracked file.txt").write_text("new\n")
        directory, manifest = self.snapshot()
        self.assertEqual(self.run_helper("check", str(directory)).returncode, 0)

        for field in ("paths", "untracked_read_separately"):
            with self.subTest(field=field):
                altered = {**manifest, field: []}
                (directory / "manifest.json").write_text(json.dumps(altered))
                result = self.run_helper("check", str(directory))
                self.assertEqual(result.returncode, 1, result.stdout)
                self.assertIn("snapshot path inventory is inconsistent", result.stderr)

    def test_missing_or_modified_patch_is_rejected(self):
        for remove in (False, True):
            directory, _ = self.snapshot()
            patch = directory / "branch.patch"
            if remove:
                patch.unlink()
            else:
                patch.write_text("corrupted")
            self.assertNotEqual(self.run_helper("check", str(directory)).returncode, 0)

    def test_deletion_and_binary_are_visible(self):
        (self.root / "original.txt").unlink()
        (self.root / "binary.dat").write_bytes(b"\x00\xff")
        self.git("add", ".")
        directory, manifest = self.snapshot()
        self.assertEqual(manifest["paths"], ["binary.dat", "original.txt"])
        self.assertIn("Binary files", (directory / "staged.patch").read_text())

    def snapshot_while_moving_base(self, next_base):
        self.git("branch", "review-base", self.base)
        original_inventory = context_helper.path_inventory

        def move_base(root, revisions):
            self.git("branch", "-f", "review-base", next_base)
            return original_inventory(root, revisions)

        with mock.patch.object(context_helper, "path_inventory", side_effect=move_base):
            return context_helper.snapshot(self.root.resolve(), "review-base")

    def test_snapshot_rejects_merge_base_change_during_capture(self):
        (self.root / "original.txt").write_text("feature change\n")
        self.git("add", ".")
        self.commit()

        def remove_unexpected_snapshot(result):
            self.addCleanup(shutil.rmtree, Path(result["snapshot"]))

        with mock.patch.object(context_helper, "emit", side_effect=remove_unexpected_snapshot) as emit:
            with self.assertRaisesRegex(ValueError, "merge base changed during snapshot"):
                self.snapshot_while_moving_base("HEAD")
        emit.assert_not_called()

    def test_snapshot_accepts_ref_movement_with_same_merge_base(self):
        self.git("switch", "--detach", self.base)
        (self.root / "base.txt").write_text("base change\n")
        self.git("add", ".")
        self.commit()
        next_base = self.git("rev-parse", "HEAD").stdout.strip()
        self.git("switch", "--detach", self.base)
        (self.root / "original.txt").write_text("feature change\n")
        self.git("add", ".")
        self.commit()

        with mock.patch.object(context_helper, "emit") as emit:
            self.snapshot_while_moving_base(next_base)

        emit.assert_called_once()
        directory = Path(emit.call_args.args[0]["snapshot"])
        self.addCleanup(shutil.rmtree, directory)
        result = self.run_helper("check", str(directory))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(result.stdout)["status"], "current")

    def test_check_rejects_content_change_during_validation(self):
        changed = self.root / "original.txt"
        changed.write_text("reviewed change\n")
        directory, _ = self.snapshot()
        original_hash = context_helper.checks.file_hash

        def hash_and_edit(path):
            digest = original_hash(path)
            if path.name == "unstaged.patch":
                changed.write_text("new change on the same path\n")
            return digest

        with mock.patch.object(context_helper.checks, "file_hash", side_effect=hash_and_edit):
            with mock.patch.object(context_helper, "emit") as emit:
                with self.assertRaisesRegex(ValueError, "snapshot is stale"):
                    context_helper.validate(self.root.resolve(), directory)
                emit.assert_not_called()

    def test_check_rejects_merge_base_change_during_validation(self):
        self.git("branch", "review-base", self.base)
        (self.root / "original.txt").write_text("feature change\n")
        self.git("add", ".")
        self.commit()
        directory, _ = self.snapshot("review-base")
        original_hash = context_helper.checks.file_hash

        def hash_and_move_base(path):
            digest = original_hash(path)
            if path.name == "unstaged.patch":
                self.git("branch", "-f", "review-base", "HEAD")
            return digest

        with mock.patch.object(context_helper.checks, "file_hash", side_effect=hash_and_move_base):
            with mock.patch.object(context_helper, "emit") as emit:
                with self.assertRaisesRegex(ValueError, "snapshot is stale"):
                    context_helper.validate(self.root.resolve(), directory)
                emit.assert_not_called()

    def test_invalid_base_fails_without_success_output(self):
        result = self.run_helper("snapshot", "--base", "nonexistent-ref")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(result.stdout, "")

    def test_failed_manifest_write_removes_only_the_incomplete_snapshot(self):
        with tempfile.TemporaryDirectory() as temporary:
            store = Path(temporary)
            previous = store / "codex-context-previous"
            previous.mkdir()
            patch = previous / "branch.patch"
            patch.write_text("keep previous patch")
            original_write = Path.write_text

            def fail_manifest(path, *args, **kwargs):
                if path.name == "manifest.json":
                    original_write(path, "partial manifest")
                    raise OSError(errno.ENOSPC, "No space left on device")
                return original_write(path, *args, **kwargs)

            with mock.patch.object(tempfile, "tempdir", temporary):
                with mock.patch.object(Path, "write_text", fail_manifest):
                    with mock.patch.object(context_helper, "emit") as emit:
                        with self.assertRaisesRegex(OSError, "No space left on device"):
                            context_helper.snapshot(self.root.resolve(), self.base)
                    emit.assert_not_called()

            self.assertEqual(list(store.glob("codex-context-*")), [previous])
            self.assertEqual(patch.read_text(), "keep previous patch")

    def test_failed_patch_command_removes_partial_output(self):
        run = subprocess.run

        def fail_patch(command, **kwargs):
            output = kwargs.get("stdout")
            if Path(getattr(output, "name", ".")).name == "staged.patch":
                output.write(b"partial patch")
                raise subprocess.CalledProcessError(1, command)
            return run(command, **kwargs)

        with tempfile.TemporaryDirectory() as temporary:
            with mock.patch.object(tempfile, "tempdir", temporary):
                with mock.patch.object(subprocess, "run", side_effect=fail_patch):
                    with self.assertRaises(subprocess.CalledProcessError):
                        context_helper.snapshot(self.root.resolve(), self.base)
            self.assertEqual(list(Path(temporary).glob("codex-context-*")), [])

    def test_inventory_does_not_print_instruction_content(self):
        (self.root / "AGENTS.md").write_text("PRIVATE INSTRUCTION BODY")
        result = self.run_helper("inventory")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertNotIn("PRIVATE INSTRUCTION BODY", result.stdout)
        self.assertEqual(json.loads(result.stdout)["files"], 1)


if __name__ == "__main__":
    unittest.main()
