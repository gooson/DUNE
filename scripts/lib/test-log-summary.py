#!/usr/bin/env python3
"""Print a bounded summary of an xcodebuild test log."""

import argparse
import re
import sys
from collections import deque
from pathlib import Path


EXECUTED = re.compile(
    r"Executed (\d+) tests?, with (?:(\d+) tests? skipped and )?(\d+) failures?\b(?: \((\d+) unexpected\))?"
)
SWIFT_FAILURE_SYMBOLS = r"✘\U00100884"
SWIFT_PASS_SYMBOLS = r"✔━\U0010105B\U00100882"
SWIFT_TESTING = re.compile(
    rf"(?:[{SWIFT_PASS_SYMBOLS}{SWIFT_FAILURE_SYMBOLS}]\s+)?"
    r"Test run with (\d+) tests?(?: in \d+ suites?)? (passed|failed)\b"
)
SWIFT_RUN_START = re.compile(r"[◇\U001007C8]\s+Test run started\.$")
# Prefer a complete status after the verbose alias or the compact display name.
SWIFT_INCOMPLETE = re.compile(
    r'''[➜\U0010065F]\s+Test (?:".*?" \(aka '[^']*'\)|(?P<compact>".*?")|[^"].*?) '''
    r"(?:(?P<skipped>skipped)|was cancelled after \d+(?:\.\d+)? seconds?(?: with [^\".:]+)?)"
    r'''(?:\.|:(?(compact) (?:"(?:[^"\\]|\\.)*"|[^"]*)|.*))$'''
)
# Keep pass evidence conservative for older or less structured console messages.
SWIFT_LEGACY_INCOMPLETE = re.compile(
    r"[➜\U0010065F]\s+Test .+? (?:(?P<skipped>skipped)[.:]|was cancelled after )"
)
# Match both console renderings before checking generic compiler diagnostics.
SWIFT_EVENT = re.compile(
    rf"(?:^|\s)(?:(?P<failure>[{SWIFT_FAILURE_SYMBOLS}])|"
    rf"[{SWIFT_PASS_SYMBOLS}◇➜\U001007C8\U0010065F\U001001FF]|\u26a0\ufe0e?)"
    r"\s+(?:Test|Suite)\s+(?P<message>.+)$"
)
SWIFT_ISSUE = re.compile(r" recorded an issue(?: at | with \d+ arguments?\b|:)")
FAILURE = re.compile(
    r"(?:^|\s)(?:error:|Testing failed:|Test Case .+ failed(?: \(|\.?$)|"
    r"\*\* TEST FAILED \*\*|Assertion Failure|failed - )",
    re.IGNORECASE,
)
MAX_FAILURES = 12
MAX_LINE_LENGTH = 300


def summarize(
    log_path: Path, exit_status: int, label: str, *, require_pass: bool = False
) -> tuple[str, bool]:
    failures: deque[tuple[int, str]] = deque(maxlen=MAX_FAILURES - 1)
    first_failure = None
    first_swift_issue = None
    failure_count = 0
    has_pass = False
    swift_skips = 0
    swift_cancellations = 0
    count = None
    reported_skips = None
    reported_cancellations = 0
    reported_failures = None

    with log_path.open("r", encoding="utf-8", errors="replace") as log:
        for line_number, raw_line in enumerate(log, 1):
            line = raw_line.strip()
            match = EXECUTED.match(line)
            if match:
                count = int(match.group(1))
                reported_skips = int(match.group(2) or 0)
                reported_cancellations = 0
                reported_failures = int(match.group(3))
                if count > reported_skips and reported_failures == 0:
                    has_pass = True
            else:
                match = SWIFT_TESTING.match(line)
                if match:
                    count = int(match.group(1))
                    reported_skips = swift_skips
                    reported_cancellations = swift_cancellations
                    reported_failures = None
                    # The Swift Testing total includes skipped and cancelled tests.
                    if count > swift_skips + swift_cancellations and match.group(2) == "passed":
                        has_pass = True
                    swift_skips = 0
                    swift_cancellations = 0
                elif SWIFT_RUN_START.match(line):
                    # A new run can follow an interrupted run without a summary.
                    swift_skips = 0
                    swift_cancellations = 0
                elif incomplete := (
                    SWIFT_INCOMPLETE.match(line) or SWIFT_LEGACY_INCOMPLETE.match(line)
                ):
                    if incomplete.group("skipped"):
                        swift_skips += 1
                    else:
                        swift_cancellations += 1

            if exit_status == 0:
                continue

            swift_issue = False
            event = SWIFT_EVENT.search(line)
            if event:
                if not event.group("failure"):
                    continue
                swift_issue = bool(SWIFT_ISSUE.search(event.group("message")))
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

    missing_pass = require_pass and exit_status == 0 and not has_pass
    if exit_status != 0:
        status = f"failed (exit {exit_status})"
    elif missing_pass:
        status = "failed (no positive passing-test count)"
    else:
        status = "passed"
    lines = [f"{label}: {status}",
             f"Last reported test count: {count if count is not None else 'unknown'}"]
    if reported_failures is not None:
        lines.append(f"Last reported failures: {reported_failures}")
    if reported_skips:
        lines.append(f"Last reported skips: {reported_skips}")
    if reported_cancellations:
        lines.append(f"Last reported cancellations: {reported_cancellations}")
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
    return "\n".join(lines), missing_pass


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("log_path", type=Path)
    parser.add_argument("exit_status", type=int)
    parser.add_argument("label")
    parser.add_argument("--require-pass", action="store_true",
                        help="reject a successful xcodebuild exit without a passing-test count")
    args = parser.parse_args()
    try:
        summary, missing_pass = summarize(
            args.log_path, args.exit_status, args.label, require_pass=args.require_pass,
        )
    except OSError as error:
        detail = error.strerror or str(error)
        print(f"{args.label}: cannot read test log {str(args.log_path)!r}: {detail}", file=sys.stderr)
        return 1
    print(summary)
    return int(missing_pass)


if __name__ == "__main__":
    raise SystemExit(main())
