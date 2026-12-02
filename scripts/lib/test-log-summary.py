#!/usr/bin/env python3
"""Print a bounded summary of an xcodebuild test log."""

import argparse
import re
from collections import deque
from pathlib import Path


EXECUTED = re.compile(
    r"Executed (\d+) tests?, with (?:(\d+) tests? skipped and )?(\d+) failures?(?: \((\d+) unexpected\))?"
)
SWIFT_TESTING = re.compile(r"Test run with (\d+) tests?(?: in [1-9]\d* suites?)? (?:passed|failed)")
SWIFT_EVENT = re.compile(r"(?:^|\s)([◇✔✘✗↷±]) (Test|Suite) (.+)$")
SWIFT_ISSUE = re.compile(r" recorded an issue(?: at |:)")
SWIFT_FAILED = re.compile(r" failed after \d+(?:\.\d+)? seconds?\b")
FAILURE = re.compile(
    r"(?:^|\s)(?:error:|Testing failed:|Test Case .+ failed(?: \(|\.?$)|"
    r"\*\* TEST FAILED \*\*|Assertion Failure|failed - )",
    re.IGNORECASE,
)
MAX_FAILURES = 12
MAX_LINE_LENGTH = 300


def summarize(log_path: Path, exit_status: int, label: str) -> str:
    failures: deque[tuple[int, str]] = deque(maxlen=MAX_FAILURES - 1)
    first_failure = None
    first_swift_issue = None
    failure_count = 0
    count = None
    reported_skips = None
    reported_failures = None

    with log_path.open("r", encoding="utf-8", errors="replace") as log:
        for line_number, raw_line in enumerate(log, 1):
            line = raw_line.strip()
            match = EXECUTED.search(line)
            if match:
                count = int(match.group(1))
                reported_skips = int(match.group(2) or 0)
                reported_failures = int(match.group(3))
            else:
                match = SWIFT_TESTING.search(line)
                if match:
                    count = int(match.group(1))
                    reported_skips = None
                    reported_failures = None

            if exit_status == 0:
                continue

            swift_issue = False
            event = SWIFT_EVENT.search(line)
            if event:
                symbol, kind, message = event.groups()
                if symbol not in {"✘", "✗"}:
                    continue
                swift_issue = kind == "Test" and bool(SWIFT_ISSUE.search(message))
                if not swift_issue and not SWIFT_FAILED.search(message):
                    continue
            elif not FAILURE.search(line):
                continue

            failure_count += 1
            detail = line[:MAX_LINE_LENGTH]
            if len(line) > MAX_LINE_LENGTH:
                detail += "…"
            entry = (line_number, detail)
            if swift_issue and first_swift_issue is None:
                first_swift_issue = entry
            if first_failure is None:
                first_failure = entry
            elif first_failure[1] != detail and all(item[1] != detail for item in failures):
                failures.append(entry)

    status = "passed" if exit_status == 0 else f"failed (exit {exit_status})"
    lines = [f"{label}: {status}",
             f"Last reported test count: {count if count is not None else 'unknown'}"]
    if reported_failures is not None:
        lines.append(f"Last reported failures: {reported_failures}")
    if reported_skips:
        lines.append(f"Last reported skips: {reported_skips}")
    if exit_status != 0:
        lines.append("Failure details:")
        if failure_count:
            leading = [first_failure]
            if first_swift_issue and first_swift_issue[1] != first_failure[1]:
                leading.append(first_swift_issue)
            recent_count = MAX_FAILURES - len(leading)
            leading_details = {detail for _, detail in leading}
            recent = [entry for entry in failures if entry[1] not in leading_details]
            if failure_count > MAX_FAILURES:
                shown = "first"
                if len(leading) > 1:
                    shown += ", first Swift Testing issue"
                lines.append(
                    f"  Showing {shown} and up to {recent_count} recent distinct lines "
                    f"of {failure_count} matching lines:"
                )
            for line_number, detail in sorted(leading + recent[-recent_count:]):
                lines.append(f"  {line_number}: {detail}")
        else:
            lines.append("  No failure detail found in log.")
    lines.append(f"Full log: {log_path.resolve()}")
    return "\n".join(lines)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("log_path", type=Path)
    parser.add_argument("exit_status", type=int)
    parser.add_argument("label")
    args = parser.parse_args()
    print(summarize(args.log_path, args.exit_status, args.label))


if __name__ == "__main__":
    main()
