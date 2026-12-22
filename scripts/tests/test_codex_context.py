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

    def test_instruction_sections_emit_original_text_once(self):
        document = self.root / "skill.md"
        document.write_text("# Skill\nIntro\n## Common\n공통 규칙\n```md\n## Example\n```\n"
                            "### Child\nChild rule\n## Ship\nShip rule\n", encoding="utf-8")
        result = self.run_helper("instructions", "skill.md::Common", "skill.md::Common",
                                 "skill.md::Ship")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.count("공통 규칙"), 1)
        self.assertIn("```md\n## Example\n```\n", result.stdout)
        self.assertIn("## Ship\nShip rule", result.stdout)
        self.assertNotIn("Child rule", result.stdout)

        index = self.run_helper("instructions", "--index", "skill.md")
        self.assertEqual(index.returncode, 0, index.stderr)
        self.assertIn("## Common | lines 3-7", index.stdout)
        self.assertIn("### Child | lines 8-9", index.stdout)
        self.assertNotIn("Example | lines", index.stdout)
        whole = self.run_helper("instructions", "skill.md::Ship", "skill.md")
        self.assertEqual(whole.stdout.count("Ship rule"), 1)
        self.assertIn(document.read_text(encoding="utf-8"), whole.stdout)

    def test_instruction_output_budget_never_returns_partial_rules(self):
        (self.root / "skill.md").write_text("# Skill\n규칙\n", encoding="utf-8")
        result = self.run_helper("instructions", "skill.md", "--max-bytes", "20")
        self.assertEqual(result.returncode, 1)
        self.assertEqual(result.stdout, "")
        self.assertIn("instruction output requires", result.stderr)

    def test_instruction_rejects_ambiguous_missing_or_external_sections(self):
        (self.root / "skill.md").write_text("# Common\nA\n# Common\nB\n")
        for selector in ("skill.md::Common", "skill.md::Missing", "../outside.md", "original.txt"):
            with self.subTest(selector=selector):
                result = self.run_helper("instructions", selector)
                self.assertEqual(result.returncode, 1)
                self.assertEqual(result.stdout, "")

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

    def test_handoff_binds_snapshot_identity_without_patch_bodies(self):
        (self.root / "original.txt").write_text("PRIVATE PATCH BODY\n")
        (self.root / "private.txt").write_text("PRIVATE UNTRACKED BODY\n")
        directory, manifest = self.snapshot()

        result = self.run_helper(
            "handoff", str(directory), "--phase", "Work/tooling", "--next-task", "Review diff",
            "--evidence", "tooling-contracts", "--evidence", "Review/quality:v1",
        )

        self.assertEqual(result.returncode, 0, result.stderr)
        handoff = json.loads(result.stdout)
        self.assertEqual(handoff["snapshot"], str(directory.resolve()))
        self.assertEqual(handoff["snapshot_status"], "current")
        self.assertEqual(handoff["head"], self.git("rev-parse", "HEAD").stdout.strip())
        for field in ("base", "merge_base", "fingerprint"):
            self.assertEqual(handoff[field], manifest[field])
        self.assertEqual(handoff["tracked_paths"], 1)
        self.assertEqual(handoff["untracked_paths"], 1)
        self.assertEqual(handoff["phase"], "Work/tooling")
        self.assertEqual(handoff["next_task"], "Review diff")
        self.assertEqual(handoff["evidence_ids"], ["tooling-contracts", "Review/quality:v1"])
        self.assertFalse(handoff["review_passed"])
        self.assertIn("unverified references", handoff["note"])
        self.assertIn("codex-pipeline.py check", handoff["note"])
        self.assertNotIn("PRIVATE", result.stdout)
        self.assertNotIn("private.txt", result.stdout)

    def test_handoff_rejects_stale_snapshot_or_missing_patch(self):
        (self.root / "original.txt").write_text("first change\n")
        directory, _ = self.snapshot()
        args = ("handoff", str(directory), "--phase", "Work", "--next-task", "Review")
        (self.root / "original.txt").write_text("changed after snapshot\n")
        result = self.run_helper(*args)
        self.assertEqual(result.returncode, 1)
        self.assertEqual(result.stdout, "")
        self.assertIn("snapshot is stale", result.stderr)

        (self.root / "original.txt").write_text("first change\n")
        (directory / "staged.patch").unlink()
        result = self.run_helper(*args)
        self.assertEqual(result.returncode, 1)
        self.assertEqual(result.stdout, "")

    def test_handoff_rejects_missing_or_blank_snapshot_inputs(self):
        directory, _ = self.snapshot()
        for target, phase, task in ((directory / "missing", "Work", "Review"),
                                    (directory, "", "Review"), (directory, "Work", " ")):
            with self.subTest(target=target, phase=phase, task=task):
                result = self.run_helper("handoff", str(target), "--phase", phase,
                                         "--next-task", task)
                self.assertEqual(result.returncode, 1)
                self.assertEqual(result.stdout, "")

    def test_handoff_bounds_metadata_without_truncating_exact_references(self):
        directory, _ = self.snapshot()
        base_args = ("handoff", str(directory))
        phase = "p" * context_helper.MAX_HANDOFF_PHASE_BYTES
        task = "t" * context_helper.MAX_HANDOFF_NEXT_TASK_BYTES
        evidence = "e" * context_helper.MAX_HANDOFF_EVIDENCE_ID_BYTES
        ids = [evidence] * context_helper.MAX_HANDOFF_EVIDENCE_IDS
        evidence_args = [argument for ident in ids for argument in ("--evidence", ident)]
        result = self.run_helper(*base_args, "--phase", phase, "--next-task", task, *evidence_args)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(result.stdout)["evidence_ids"], ids)

        for oversized_phase, oversized_task, oversized_evidence in (
            (phase + "p", task, []), (phase, task + "t", []),
            ("한" * (context_helper.MAX_HANDOFF_PHASE_BYTES // 3 + 1), task, []),
            (phase, task, ["--evidence", evidence + "e"]),
            (phase, task, evidence_args + ["--evidence", "extra-id"]),
        ):
            with self.subTest(phase=oversized_phase[:20], task_bytes=len(oversized_task),
                              evidence_count=len(oversized_evidence) // 2):
                result = self.run_helper(*base_args, "--phase", oversized_phase,
                                         "--next-task", oversized_task, *oversized_evidence)
                self.assertEqual(result.returncode, 1)
                self.assertEqual(result.stdout, "")

    def test_log_excerpt_preserves_line_numbers_and_source_byte_budget(self):
        log = self.root / "test.log"
        original = b"before\n" + b"one\n" + b"two\n" + b"after\n"
        log.write_bytes(original)
        args = ("log-excerpt", str(log), "--start-line", "2", "--end-line", "3")

        full = self.run_helper(*args, "--max-bytes", "8")
        clipped = self.run_helper(*args, "--max-bytes", "6")
        self.assertEqual(full.returncode, 0, full.stderr)
        self.assertEqual(clipped.returncode, 0, clipped.stderr)
        value = json.loads(full.stdout)
        self.assertEqual(value["log"], str(log.resolve()))
        self.assertEqual((value["start_line"], value["end_line"], value["last_included_line"]), (2, 3, 3))
        self.assertEqual(value["source_bytes"], 8)
        self.assertFalse(value["truncated"])
        self.assertEqual(value["excerpt"], "one\ntwo\n")
        value = json.loads(clipped.stdout)
        self.assertEqual(value["source_bytes"], 6)
        self.assertEqual(value["last_included_line"], 3)
        self.assertTrue(value["truncated"])
        self.assertEqual(value["excerpt"], "one\ntw")
        self.assertNotIn("before", full.stdout)
        self.assertNotIn("after", full.stdout)
        self.assertEqual(log.read_bytes(), original)

    def test_log_excerpt_caps_long_lines_and_handles_unterminated_final_line(self):
        log = self.root / "test.log"
        log.write_bytes(b"x" * (2 * 1024 * 1024) + b"\n" +
                        b"y" * (2 * 1024 * 1024) + b"\n" + "마지막".encode("utf-8"))
        result = self.run_helper("log-excerpt", str(log), "--start-line", "2",
                                 "--end-line", "3", "--max-bytes", "50")
        self.assertEqual(result.returncode, 0, result.stderr)
        value = json.loads(result.stdout)
        self.assertTrue(value["truncated"])
        self.assertEqual(value["last_included_line"], 2)
        self.assertEqual(value["excerpt"], "y" * 50)
        self.assertEqual(value["source_bytes"], 50)

        result = self.run_helper("log-excerpt", str(log), "--start-line", "3",
                                 "--end-line", "3", "--max-bytes", "9")
        self.assertEqual(result.returncode, 0, result.stderr)
        value = json.loads(result.stdout)
        self.assertFalse(value["truncated"])
        self.assertEqual(value["excerpt"], "마지막")
        self.assertEqual(value["source_bytes"], 9)

    def test_log_excerpt_newline_and_eof_at_read_chunk_boundary(self):
        log = self.root / "test.log"
        size = context_helper.MAX_LOG_EXCERPT_BYTES
        log.write_bytes(b"x" * (size - 1) + b"\n" + b"y" * size + b"\n" + b"z" * size)
        for line, expected, truncated in ((1, "x" * (size - 1) + "\n", False),
                                          (2, "y" * size, True), (3, "z" * size, False)):
            with self.subTest(line=line):
                result = self.run_helper("log-excerpt", str(log), "--start-line", str(line),
                                         "--end-line", str(line), "--max-bytes", str(size))
                self.assertEqual(result.returncode, 0, result.stderr)
                value = json.loads(result.stdout)
                self.assertEqual(value["excerpt"], expected)
                self.assertEqual(value["last_included_line"], line)
                self.assertEqual(value["source_bytes"], size)
                self.assertEqual(value["truncated"], truncated)

        result = self.run_helper("log-excerpt", str(log), "--start-line", "3",
                                 "--end-line", "4", "--max-bytes", "10")
        self.assertEqual(result.returncode, 1)
        self.assertEqual(result.stdout, "")
        log.write_bytes(b"")
        result = self.run_helper("log-excerpt", str(log), "--start-line", "1",
                                 "--end-line", "1", "--max-bytes", "10")
        self.assertEqual(result.returncode, 1)
        self.assertEqual(result.stdout, "")

    def test_log_excerpt_uses_bounded_reads_even_while_skipping_a_line(self):
        log = self.root / "test.log"
        size = context_helper.MAX_LOG_EXCERPT_BYTES
        log.write_bytes(b"x" * (size * 3) + b"\n" + b"y" * (size * 3) + b"\n")
        with log.open("rb") as source, mock.patch.object(Path, "open") as open_log:
            reader = open_log.return_value.__enter__.return_value
            reader.readline.side_effect = source.readline
            with mock.patch.object(context_helper, "emit") as emit:
                context_helper.log_excerpt(log, 2, 2, 10)

            self.assertGreater(reader.readline.call_count, 2)
            for call in reader.readline.call_args_list:
                self.assertEqual(call.args, (size,))
            self.assertEqual(emit.call_args.args[0]["excerpt"], "y" * 10)

    def test_log_excerpt_rejects_invalid_range_or_byte_limit(self):
        log = self.root / "test.log"
        log.write_text("line one\nline two\n")
        for start, end, limit in ((0, 1, 8), (2, 1, 8), (1, 3, 1), (3, 3, 8),
                                  (1, 1, 0), (1, 1, context_helper.MAX_LOG_EXCERPT_BYTES + 1)):
            with self.subTest(start=start, end=end, limit=limit):
                result = self.run_helper("log-excerpt", str(log), "--start-line", str(start),
                                         "--end-line", str(end), "--max-bytes", str(limit))
                self.assertEqual(result.returncode, 1)
                self.assertEqual(result.stdout, "")
        log.unlink()
        result = self.run_helper("log-excerpt", str(log), "--start-line", "1",
                                 "--end-line", "1", "--max-bytes", "8")
        self.assertEqual(result.returncode, 1)
        self.assertEqual(result.stdout, "")


if __name__ == "__main__":
    unittest.main()
