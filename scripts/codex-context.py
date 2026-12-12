#!/usr/bin/env python3
"""Inventory instruction sizes or save one review snapshot without printing bodies."""

import argparse
import importlib.util
import json
from pathlib import Path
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
    if (checks.fingerprint(root) != manifest["fingerprint"]
            or merge_base(root, manifest["base"]) != ancestor):
        raise ValueError("snapshot is stale; collect current changes")
    emit({"snapshot": str(directory), "status": "current", "review_passed": False})


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="action", required=True)
    commands.add_parser("inventory")
    create = commands.add_parser("snapshot")
    create.add_argument("--base", required=True)
    check = commands.add_parser("check")
    check.add_argument("directory", type=Path)
    args = parser.parse_args()
    try:
        root = checks.repo_root()
        if args.action == "inventory":
            inventory(root)
        elif args.action == "snapshot":
            snapshot(root, args.base)
        else:
            validate(root, args.directory)
        return 0
    except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError) as error:
        print(f"context failed: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
