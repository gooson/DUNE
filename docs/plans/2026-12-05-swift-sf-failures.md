---
topic: Swift Testing failure details with SF Symbols
date: 2026-12-05
status: approved
confidence: high
related_solutions:
  - docs/solutions/testing/2026-12-02-test-failure-summary.md
  - docs/solutions/testing/2026-12-05-swift-summary-skips.md
related_brainstorms: []
---

# Implementation Plan: Swift Testing Failure Details with SF Symbols

## Context

The shared xcodebuild log summarizer counts a failed Swift Testing run with an SF Symbols prefix, but drops the issue line containing the source location and expectation. A minimal SF-formatted failure log reproduces the omission against the confirmed main revision.

## Requirements

- Recognize source-located failures in the regular Unicode and SF Symbols formats. Keep the original line and location.
- Exclude Swift Testing starts, skips, passes, known issues and warnings from failure details even when their text contains diagnostic keywords. Keep existing XCTest and compiler diagnostics, counters and exit semantics.

## Approach

Classify both output formats at the existing Swift event matcher. Reuse the existing diagnostic selection and output limit. The Swift Testing [symbol definitions](https://github.com/swiftlang/swift-testing/blob/main/Sources/Testing/Events/Recorder/Event.Symbol.swift#L69-L88) establish the mapping.

| Alternative | Decision |
|---|---|
| Classify failures by message text | Reuse event symbols because test names and comments can contain diagnostic text. |
| Normalize every log line first | Match the supported prefixes directly so the summary retains the original log line. |

## Affected Files

| File | Change |
|---|---|
| `scripts/lib/test-log-summary.py` | Recognize Swift Testing SF Symbols when classifying failure details. |
| `scripts/tests/test_test_log_summary.py` | Exercise the CLI with SF-formatted failure and nonfailure events. |

## Implementation Steps

1. Add CLI cases that expose the missing source location and incorrectly surfaced SF nonfailure events.
2. Extend the existing matcher for the SF counterparts and the recorder's separator whitespace. Reuse the failure-symbol set in the summary and event classifiers.
3. Run the summarizer, unit and iOS/Watch UI runner contracts. Run Bash syntax checks, relevant dry runs, parity and diff checks.

## Edge Cases

- Multiple spaces between a symbol and a message.
- Known issues and warnings containing `error:` on an otherwise failing run.
- Failure run count, positive-pass guard, source location retention and bounded details.

## Testing Strategy

Run the new cases against the baseline and then all relevant host Python contracts. The only runtime change is reading completed log output. The iOS and Watch unit runners and both UI runners consume the same helper. UI receipt verification, app sources, launch arguments, installation and seed data are outside the affected behavior. Use the UI planner at Plan, UI Test and Resolve.

## Risks

A too-broad matcher could hide genuine compiler errors. Retain the test or suite event boundary and run the existing XCTest and compiler fixtures.

## Confidence Assessment

High. The current omission is reproducible at the CLI and both prefix formats have an upstream definition.
