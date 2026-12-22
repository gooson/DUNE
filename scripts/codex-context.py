#!/usr/bin/env python3
"""Inventory instructions, validate review context, or read a bounded log excerpt."""

import argparse
import hashlib
import importlib.util
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile


sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location(
    "codex_check", Path(__file__).with_name("codex-check.py"))
checks = importlib.util.module_from_spec(spec)
spec.loader.exec_module(checks)

DIFF_OPTIONS = ("--no-ext-diff", "--no-textconv", "--no-renames")
MAX_LOG_EXCERPT_BYTES = 16 * 1024
MAX_HANDOFF_PHASE_BYTES = 128
MAX_HANDOFF_NEXT_TASK_BYTES = 1024
MAX_HANDOFF_EVIDENCE_IDS = 16
MAX_HANDOFF_EVIDENCE_ID_BYTES = 128
DEFAULT_INSTRUCTION_BYTES = 16 * 1024
MARKDOWN_HEADING = re.compile(r"^ {0,3}(#{1,6})[ \t]+(.+?)\s*$")
MARKDOWN_FENCE = re.compile(r"^ {0,3}(`{3,}|~{3,})(.*)$")


def emit(value):
    print(json.dumps(value, ensure_ascii=True, indent=2))


def inventory(root):
    paths = {root / name for name in ("AGENTS.md", "CLAUDE.md")}
    for directory in (".codex", ".claude"):
        paths.update(path for path in (root / directory).rglob("*.md")
                     if "worktrees" not in path.relative_to(root / directory).parts)
    rows = sorted(({"path": str(path.relative_to(root)), "bytes": path.stat().st_size}
                   for path in paths if path.is_file()),
                  key=lambda row: (-row["bytes"], row["path"]))
    emit({"files": len(rows), "total_bytes": sum(row["bytes"] for row in rows),
          "largest_10": rows[:10], "token_count": "unknown",
          "note": "File sizes only; this is not automatic context usage or a rule skip list."})


def instruction_sections(lines):
    headings = []
    fence = None
    for index, line in enumerate(lines):
        marker = MARKDOWN_FENCE.match(line.rstrip("\r\n"))
        if marker:
            symbol = marker[1]
            if fence is None:
                fence = symbol
            elif symbol[0] == fence[0] and len(symbol) >= len(fence) and not marker[2].strip():
                fence = None
            continue
        if fence is not None:
            continue
        heading = MARKDOWN_HEADING.match(line)
        if heading:
            title = re.sub(r"\s+#+\s*$", "", heading[2]).strip()
            headings.append((title, len(heading[1]), index))
    return [(title, level, start, headings[i + 1][2] if i + 1 < len(headings) else len(lines))
            for i, (title, level, start) in enumerate(headings)]


def instructions(root, selectors, index_only, max_bytes):
    if max_bytes <= 0:
        raise ValueError("instruction byte budget must be positive")
    requested = {}
    for selector in selectors:
        path_text, separator, title = selector.partition("::")
        if not path_text or (separator and not title):
            raise ValueError(f"invalid instruction selector: {selector}")
        if index_only and separator:
            raise ValueError("instruction index accepts document paths only")
        path = (root / path_text).resolve()
        if not path.is_relative_to(root) or path.suffix != ".md" or not path.is_file():
            raise ValueError(f"instruction document must be a markdown file within worktree: {path_text}")
        requested.setdefault(path, set()).add(title if separator else None)

    blocks = []
    for path, titles in requested.items():
        raw = path.read_bytes()
        lines = raw.decode("utf-8").splitlines(keepends=True)
        sections = instruction_sections(lines)
        relative = path.relative_to(root)
        digest = hashlib.sha256(raw).hexdigest()
        label = f"{relative} (sha256={digest}, {len(raw)} source bytes)"
        if index_only:
            blocks.append(label + "\n")
            for title, level, start, end in sections:
                size = len("".join(lines[start:end]).encode("utf-8"))
                blocks.append(f"  {'#' * level} {title} | lines {start + 1}-{end} | {size} bytes\n")
            continue
        if None in titles:
            blocks.append(f"--- {label}, full source ---\n" + "".join(lines) + "\n")
            continue
        for title in titles:
            matches = [entry for entry in sections if entry[0] == title]
            if len(matches) != 1:
                raise ValueError(f"section must match exactly one heading in {relative}: {title}")
        for title, _, start, end in sections:
            if title in titles:
                blocks.append(f"--- {label}, lines {start + 1}-{end} ---\n" +
                              "".join(lines[start:end]) + "\n")

    output = "".join(blocks)
    size = len(output.encode("utf-8"))
    if size > max_bytes:
        raise ValueError(f"instruction output requires {size} bytes (budget {max_bytes}); "
                         "select fewer sections or explicitly increase --max-bytes")
    sys.stdout.write(output)


def path_inventory(root, revisions):
    tracked = set()
    for args in revisions:
        changed = checks.git(root, "diff", *DIFF_OPTIONS, "--name-only", "-z", *args, "--")
        tracked.update(changed.split(b"\0"))
    untracked = checks.git(root, "ls-files", "--others", "--exclude-standard", "-z")
    return {
        "paths": sorted(p.decode(errors="surrogateescape") for p in tracked if p),
        "untracked_read_separately": sorted(
            p.decode(errors="surrogateescape") for p in untracked.split(b"\0") if p
        ),
    }


def patch_revisions(ancestor):
    # Separate index/worktree patches preserve staged edits reverted in the worktree.
    return {
        "branch.patch": (ancestor, "HEAD"),
        "staged.patch": ("--cached", "HEAD"),
        "unstaged.patch": (),
    }


def merge_base(root, base):
    return checks.git(root, "merge-base", "HEAD", base).decode().strip()


def snapshot(root, base):
    before = checks.fingerprint(root)
    ancestor = merge_base(root, base)
    patches = patch_revisions(ancestor)
    paths = path_inventory(root, patches.values())
    destination = Path(tempfile.mkdtemp(prefix="codex-context-"))
    try:
        for name, revisions in patches.items():
            with (destination / name).open("wb") as output:
                subprocess.run(["git", "diff", *DIFF_OPTIONS, *revisions, "--"], cwd=root,
                               stdout=output, check=True)
        if before != checks.fingerprint(root):
            raise ValueError("worktree changed during snapshot; do not reuse")
        if merge_base(root, base) != ancestor:
            raise ValueError("merge base changed during snapshot; collect again")
        manifest = {"root": str(root), "base": base, "merge_base": ancestor,
                    "fingerprint": before,
                    **paths,
                    "patches": {name: checks.file_hash(destination / name) for name in patches},
                    "note": "Binary bodies and untracked content require separate inspection. Not review/test evidence."}
        (destination / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
        patch_bytes = sum((destination / name).stat().st_size for name in patches)
    except BaseException:
        # An interrupted build can also leave patch contents in the temporary directory.
        try:
            shutil.rmtree(destination)
        except OSError as error:
            print(f"snapshot cleanup failed for {destination}: {error}", file=sys.stderr)
        raise
    emit({"snapshot": str(destination), "tracked_paths": len(manifest["paths"]),
          "untracked_paths": len(manifest["untracked_read_separately"]),
          "patch_bytes": patch_bytes,
          "note": manifest["note"]})


def validate(root, directory):
    manifest = json.loads((directory / "manifest.json").read_text())
    ancestor = merge_base(root, manifest["base"])
    if manifest["root"] != str(root) or manifest["merge_base"] != ancestor:
        raise ValueError("snapshot is stale; collect current changes")
    patches = patch_revisions(ancestor)
    paths = path_inventory(root, patches.values())
    if any(manifest.get(key) != value for key, value in paths.items()):
        raise ValueError("snapshot path inventory is inconsistent; collect current changes")
    for name in patches:
        if checks.file_hash(directory / name) != manifest["patches"][name]:
            raise ValueError("snapshot patch is missing or modified")
    # Patch verification can overlap edits or a fetch moving the review base.
    head = checks.git(root, "rev-parse", "HEAD").decode().strip()
    if (checks.fingerprint(root) != manifest["fingerprint"]
            or checks.git(root, "rev-parse", "HEAD").decode().strip() != head
            or merge_base(root, manifest["base"]) != ancestor):
        raise ValueError("snapshot is stale; collect current changes")
    return manifest, head


def handoff(root, directory, phase, next_task, evidence):
    if not all(value.strip() for value in (phase, next_task, *evidence)):
        raise ValueError("phase, next task and supplied evidence IDs must be nonempty")
    if len(phase.encode("utf-8")) > MAX_HANDOFF_PHASE_BYTES:
        raise ValueError(f"phase must be at most {MAX_HANDOFF_PHASE_BYTES} UTF-8 bytes")
    if len(next_task.encode("utf-8")) > MAX_HANDOFF_NEXT_TASK_BYTES:
        raise ValueError(f"next task must be at most {MAX_HANDOFF_NEXT_TASK_BYTES} UTF-8 bytes")
    if (len(evidence) > MAX_HANDOFF_EVIDENCE_IDS or
            any(len(value.encode("utf-8")) > MAX_HANDOFF_EVIDENCE_ID_BYTES for value in evidence)):
        raise ValueError(f"provide at most {MAX_HANDOFF_EVIDENCE_IDS} evidence IDs, each at most "
                         f"{MAX_HANDOFF_EVIDENCE_ID_BYTES} UTF-8 bytes")
    directory = directory.resolve()
    manifest, head = validate(root, directory)
    emit({"snapshot": str(directory), "snapshot_status": "current",
          "worktree": manifest["root"], "head": head, "base": manifest["base"],
          "merge_base": manifest["merge_base"], "fingerprint": manifest["fingerprint"],
          "tracked_paths": len(manifest["paths"]),
          "untracked_paths": len(manifest["untracked_read_separately"]),
          "phase": phase, "next_task": next_task, "evidence_ids": evidence,
          "review_passed": False,
          "note": "Evidence IDs are unverified references. Run codex-pipeline.py check with the original "
                  "inputs before reuse. Snapshot validation does not prove review or test success."})


def log_excerpt(path, start_line, end_line, max_bytes):
    if start_line < 1 or end_line < start_line:
        raise ValueError("line range must be positive, inclusive and ordered")
    if not 1 <= max_bytes <= MAX_LOG_EXCERPT_BYTES:
        raise ValueError(f"max-bytes must be between 1 and {MAX_LOG_EXCERPT_BYTES}")
    if not path.is_file():
        raise ValueError(f"log must be a regular file: {path}")

    excerpt = bytearray()
    last_included_line = None
    truncated = False
    line_number = 1
    last_read_line = 0
    with path.open("rb") as source:
        # A single log line can be large even when its selected excerpt is tiny.
        while chunk := source.readline(MAX_LOG_EXCERPT_BYTES):
            last_read_line = line_number
            if line_number >= start_line:
                remaining = max_bytes - len(excerpt)
                if remaining:
                    excerpt.extend(chunk[:remaining])
                    last_included_line = line_number
                if len(chunk) > remaining:
                    truncated = True
            if chunk.endswith(b"\n"):
                if line_number == end_line:
                    break
                line_number += 1
    if last_read_line < end_line:
        raise ValueError("requested line range extends beyond end of log")

    emit({"log": str(path.resolve()), "start_line": start_line, "end_line": end_line,
          "last_included_line": last_included_line, "source_bytes": len(excerpt),
          "max_bytes": max_bytes, "truncated": truncated,
          "excerpt": excerpt.decode("utf-8", errors="replace")})


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="action", required=True)
    commands.add_parser("inventory")
    read = commands.add_parser("instructions", help="read exact markdown documents or heading bodies")
    read.add_argument("selectors", nargs="+", metavar="PATH[::HEADING]")
    read.add_argument("--index", action="store_true", help="list heading titles, line ranges and sizes")
    read.add_argument("--max-bytes", type=int, default=DEFAULT_INSTRUCTION_BYTES,
                      help="maximum output bytes; no partial content is emitted if exceeded")
    create = commands.add_parser("snapshot")
    create.add_argument("--base", required=True)
    check = commands.add_parser("check")
    check.add_argument("directory", type=Path)
    transfer = commands.add_parser("handoff", help="summarize a current snapshot and evidence IDs")
    transfer.add_argument("directory", type=Path)
    transfer.add_argument("--phase", required=True, help=f"short phase, up to {MAX_HANDOFF_PHASE_BYTES} UTF-8 bytes")
    transfer.add_argument("--next-task", required=True,
                          help=f"short next task, up to {MAX_HANDOFF_NEXT_TASK_BYTES} UTF-8 bytes")
    transfer.add_argument("--evidence", action="append", default=[], metavar="ID",
                          help=f"exact pipeline check ID; up to {MAX_HANDOFF_EVIDENCE_IDS} IDs of "
                               f"{MAX_HANDOFF_EVIDENCE_ID_BYTES} UTF-8 bytes each")
    excerpt = commands.add_parser("log-excerpt", help="read selected lines with a source-byte limit")
    excerpt.add_argument("path", type=Path)
    excerpt.add_argument("--start-line", type=int, required=True)
    excerpt.add_argument("--end-line", type=int, required=True)
    excerpt.add_argument("--max-bytes", type=int, required=True,
                         help=f"maximum source bytes, up to {MAX_LOG_EXCERPT_BYTES}")
    args = parser.parse_args()
    try:
        if args.action == "log-excerpt":
            log_excerpt(args.path, args.start_line, args.end_line, args.max_bytes)
            return 0
        root = checks.repo_root()
        if args.action == "inventory":
            inventory(root)
        elif args.action == "instructions":
            instructions(root, args.selectors, args.index, args.max_bytes)
        elif args.action == "snapshot":
            snapshot(root, args.base)
        elif args.action == "check":
            validate(root, args.directory)
            emit({"snapshot": str(args.directory), "status": "current", "review_passed": False})
        else:
            handoff(root, args.directory, args.phase, args.next_task, args.evidence)
        return 0
    except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError) as error:
        print(f"context failed: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
