#!/usr/bin/env python3
"""Validate UI test evidence and optionally save a bounded, atomic result receipt."""

from __future__ import annotations

import argparse
import json
import os
import re
import sys
import tempfile
from collections.abc import Sequence
from pathlib import Path


COUNT = re.compile(r"Executed (\d+) tests?, with (?:(\d+) tests? skipped and )?(\d+) failures?\b")
CASE = re.compile(r"Test Case '-\[([A-Za-z_][\w]*)\.([A-Za-z_][\w]*) ([A-Za-z_][\w]*)\]' passed\b")
ALT_CASE = re.compile(r"Test Case '([A-Za-z_][\w]*)\.([A-Za-z_][\w]*)\.([A-Za-z_][\w]*)\(\)' passed\b")
ERROR = re.compile(r"(?:^|\s)(?:error:|Testing failed:|Test Case .* failed|Test .* failed|\*\* TEST FAILED \*\*|Assertion Failure|failed - )", re.IGNORECASE)
MAX_FAILURES = 12
MAX_LINE_LENGTH = 300


# UI test suites use top-level Swift class declarations and four-space members.
SWIFT_SUITE = re.compile(
    r"^(?:(?:private|fileprivate|internal|public|open|final|nonisolated)[ \t]+)*"
    r"class[ \t]+([A-Za-z_]\w*)\b[^{}]*\{[^\S\n]*(?://[^\n]*)?\n(.*?)^}",
    re.MULTILINE | re.DOTALL,
)
SWIFT_TEST_METHOD = re.compile(
    r"^[ ]{4}(?:(?:@objc|@MainActor|final|override|dynamic|nonisolated|public|internal|open)[ \t]+)*"
    r"func[ \t]+(test\w*)[ \t]*\(\s*\)"
    r"(?:\s+async)?(?:\s+throws(?:\([^()\n]*\))?)?(?:\s*->\s*(?:Void|\(\)))?\s*\{",
    re.MULTILINE,
)


def covers(selector: str, case: str) -> bool:
    return selector == case or case.startswith(selector + "/")


def plan_selectors(entry: dict, key: str, target: str, path: Path, field: str) -> list[str]:
    tests = entry.get(key, [])
    if not isinstance(tests, list) or not all(isinstance(test, str) and test.strip() for test in tests):
        raise ValueError(f"invalid test plan {path}, field {field}.{key} must be an array of nonempty strings")
    return [f"{target}/{test.removesuffix('()')}" for test in tests]


def check_plan(path: Path, selectors: list[str], target: str = "DUNEUITests",
               *, smoke_selectors: Sequence[str] = (), skips: Sequence[str] = ()) -> None:
    plan = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(plan, dict):
        raise ValueError(f"invalid test plan {path}, field root must be an object")
    entries = plan.get("testTargets", [])
    if not isinstance(entries, list):
        raise ValueError(f"invalid test plan {path}, field testTargets must be an array")

    target_filters = []
    for index, entry in enumerate(entries):
        field = f"testTargets[{index}]"
        if not isinstance(entry, dict):
            raise ValueError(f"invalid test plan {path}, field {field} must be an object")
        identity = entry.get("target")
        if not isinstance(identity, dict):
            raise ValueError(f"invalid test plan {path}, field {field}.target must be an object")
        name = identity.get("name")
        if not isinstance(name, str) or not name.strip():
            raise ValueError(f"invalid test plan {path}, field {field}.target.name must be a nonempty string")
        if name == target:
            selected = plan_selectors(entry, "selectedTests", target, path, field) if "selectedTests" in entry else None
            skipped = plan_selectors(entry, "skippedTests", target, path, field)
            target_filters.append((selected, skipped))
    if not target_filters:
        raise ValueError(f"test plan {path.stem} does not contain target {target}")

    if not selectors and not smoke_selectors:
        selectors = [target]
    if not skips and selectors == [target] and any(selected is None and not skipped
                                                   for selected, skipped in target_filters):
        return

    methods_by_suite: dict[str, set[str]] = {}
    for source in path.parent.rglob("*.swift"):
        for suite, body in SWIFT_SUITE.findall(source.read_text(encoding="utf-8")):
            methods_by_suite.setdefault(suite, set()).update(SWIFT_TEST_METHOD.findall(body))

    candidates = (f"{target}/{suite}/{method}" for suite, methods in methods_by_suite.items()
                  for method in methods)
    eligible_cases = {
        case for case in candidates
        if any((selected is None or any(covers(include, case) for include in selected))
               and not any(covers(skip, case) for skip in skipped)
               for selected, skipped in target_filters)
    }

    for selector in selectors:
        if selector != target:
            parts = selector.split("/")
            if parts[0] != target or len(parts) not in (2, 3):
                raise ValueError(f"invalid UI test selector: {selector}")
            suite = parts[1]
            methods = methods_by_suite.get(suite)
            if not methods:
                raise ValueError(f"unknown UI test suite: {suite}")
            if len(parts) == 3 and parts[2] not in methods:
                raise ValueError(f"unknown UI test method: {selector}")
        if not any(covers(selector, case) for case in eligible_cases):
            raise ValueError(f"test plan {path.stem} excludes requested selector {selector}")

    if not selectors and not any(covers(selector, case) for selector in smoke_selectors
                                 for case in eligible_cases):
        raise ValueError(f"test plan {path.stem} excludes all requested smoke tests for {target}")

    if skips:
        requested = [*selectors, *smoke_selectors]
        runnable_cases = {case for case in eligible_cases if not any(covers(skip, case) for skip in skips)}
        if not any(covers(selector, case) for selector in requested for case in runnable_cases):
            raise ValueError(f"skip selectors exclude all requested tests in plan {path.stem} for {target}")
        eligible_suites = {case.rsplit("/", 1)[0] for case in eligible_cases}
        runnable_suites = {case.rsplit("/", 1)[0] for case in runnable_cases}
        excluded_suites = eligible_suites - runnable_suites
        # Result verification requires a passed case for each requested suite.
        for selector in requested:
            if selector in excluded_suites:
                raise ValueError(f"skip selectors exclude all tests for requested suite {selector} in plan {path.stem}")


def read_log(path: Path, target: str) -> tuple[tuple[int, int, int] | None, set[str], list[str]]:
    count = None
    cases: set[str] = set()
    failures: list[str] = []
    with path.open(encoding="utf-8", errors="replace") as log:
        for line_number, raw in enumerate(log, 1):
            line = raw.strip()
            # XCTest records begin the stripped line, even in mixed app and test output.
            match = COUNT.match(line)
            if match:
                count = (int(match.group(1)), int(match.group(2) or 0), int(match.group(3)))
            case = CASE.match(line) or ALT_CASE.match(line)
            if case and case.group(1) == target:
                cases.add(f"{target}/{case.group(2)}/{case.group(3)}")
            if ERROR.search(line):
                entry = f"{line_number}: {line[:MAX_LINE_LENGTH]}" + ("…" if len(line) > MAX_LINE_LENGTH else "")
                if not failures or entry.split(": ", 1)[-1] not in [item.split(": ", 1)[-1] for item in failures]:
                    if len(failures) == MAX_FAILURES:
                        failures.pop(1)  # Preserve the first error and recent distinct details.
                    failures.append(entry)
    return count, cases, failures


def result(path: Path, target: str, selectors: list[str], skips: list[str], exit_status: int) -> dict:
    receipt = {
        "schema_version": 1,
        "status": "failed",
        "target": target,
        "run_exit_status": exit_status,
        "requested_selectors": selectors,
        "skipped_selectors": skips,
        "evidence_scope": {"kind": "selector_execution", "complete_test_inventory": False},
        "counts": {"executed": None, "passed": None, "skipped": None, "failed": None},
        "passed_cases": 0,
        "failures": [],
        "required_selectors_missing": [],
        "log_path": str(path.resolve()),
    }
    try:
        count, cases, failures = read_log(path, target)
    except OSError as error:
        receipt["failures"] = [f"log unavailable: {error}"]
        return receipt
    receipt["failures"] = failures
    receipt["passed_cases"] = len(cases)
    if count is not None:
        executed, skipped, failed = count
        receipt["counts"] = {
            "executed": executed, "passed": max(0, executed - skipped - failed),
            "skipped": skipped, "failed": failed,
        }
    eligible_cases = {case for case in cases if not any(covers(skip, case) for skip in skips)}
    for selector in selectors:
        if selector == target:
            continue
        # An exact method intentionally skipped by the caller has no execution obligation.
        if len(selector.split("/")) == 3 and any(covers(skip, selector) for skip in skips):
            continue
        if not any(covers(selector, case) for case in eligible_cases):
            receipt["required_selectors_missing"].append(selector)
    if exit_status != 0:
        receipt["failures"].append(f"xcodebuild exited {exit_status}")
    if count is None:
        receipt["failures"].append("UI test log has no executed-test count")
    elif count[0] == 0 or count[0] - count[1] - count[2] <= 0:
        receipt["failures"].append("UI test log has no positive passed-test count")
    elif count[2] != 0:
        receipt["failures"].append(f"UI test log reports {count[2]} failures")
    if not cases:
        receipt["failures"].append("UI test log has no identifiable passed UI test cases")
    elif not eligible_cases:
        receipt["failures"].append("all identifiable passed UI test cases match skipped selectors")
    if receipt["required_selectors_missing"]:
        receipt["failures"].append("requested UI test selector has no execution evidence")
    if not receipt["failures"]:
        receipt["status"] = "passed"
    return receipt


def same_log_and_result(log: Path, output: Path) -> bool:
    try:
        return log.samefile(output)
    except FileNotFoundError:
        return log.resolve() == output.resolve()


def write_result(path: Path, receipt: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    name = None
    try:
        with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=path.parent,
                                         prefix=f".{path.name}.", delete=False) as output:
            name = output.name
            json.dump(receipt, output, indent=2, ensure_ascii=False)
            output.write("\n")
            output.flush()
            os.fsync(output.fileno())
        os.replace(name, path)
    finally:
        if name and os.path.exists(name):
            os.unlink(name)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--check-plan", type=Path)
    mode.add_argument("--log", type=Path)
    parser.add_argument("--target", choices=("DUNEUITests", "DUNEWatchUITests"), default="DUNEUITests")
    parser.add_argument("--only", action="append", default=[])
    parser.add_argument("--smoke-only", action="append", default=[],
                        help="require a runnable smoke test in plan mode when --only is absent")
    parser.add_argument("--skip", action="append", default=[])
    parser.add_argument("--exit-status", type=int, default=0)
    parser.add_argument("--result-json", type=Path)
    args = parser.parse_args()
    if args.smoke_only and not args.check_plan:
        parser.error("--smoke-only requires --check-plan")
    try:
        if args.check_plan:
            check_plan(args.check_plan, args.only, args.target,
                       smoke_selectors=args.smoke_only, skips=args.skip)
            return 0
        if args.result_json and same_log_and_result(args.log, args.result_json):
            raise ValueError("--result-json must refer to a different file than --log")
        receipt = result(args.log, args.target, args.only, args.skip, args.exit_status)
        if args.result_json:
            write_result(args.result_json, receipt)
        if receipt["status"] != "passed":
            print("UI test verification failed: " + "; ".join(receipt["failures"]), file=sys.stderr)
            if receipt["required_selectors_missing"]:
                print("Missing: " + ", ".join(receipt["required_selectors_missing"]), file=sys.stderr)
            return 1
        print(f"Verified UI test execution: {receipt['counts']['executed']} reported, {receipt['passed_cases']} passed cases")
    except (OSError, ValueError, json.JSONDecodeError) as error:
        print(f"UI test verification failed: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
