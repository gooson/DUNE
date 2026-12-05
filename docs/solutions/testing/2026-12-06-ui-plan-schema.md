---
tags: [xctestplan, ios, watchos, ui-testing, preflight, json-validation]
category: testing
date: 2026-12-06
status: implemented
severity: important
related_files: [scripts/lib/verify-ui-test-log.py, scripts/tests/test_ui_test_runner.py]
related_solutions: [2026-12-05-ui-plan-selection.md, 2026-12-05-ui-plan-target-preflight.md]
---

# Reject malformed UI test plans before selecting tests

## Problem

When `skippedTests` held a string instead of an array, the preflight verifier interpreted each character as a separate selector. A method in the intended skipped suite could then pass preflight. Malformed JSON shapes such as a top-level array or null `testTargets` also printed uncaught tracebacks.

## Solution

The shared verifier checks the root, target entries, and the selected and skipped arrays for the requested target before evaluating eligibility. Invalid input produces exit status 1 with the plan path and field location. Filters are validated before checking for an unrestricted matching target. Missing `selectedTests` still permits all otherwise eligible tests, and an empty selection still permits none.

## Prevention

Run the verifier contracts when modifying Xcode plan parsing. The fixtures cover malformed filters on iOS and Watch, invalid target structure, and an unrestricted block followed by a malformed matching block.

```bash
python3 -B -m unittest -v scripts.tests.test_ui_test_runner.LogVerifierTests
```

## Lessons Learned

Successful JSON decoding establishes syntax. Validate the types of consumed fields before interpreting list membership or applying an unrestricted plan shortcut.
