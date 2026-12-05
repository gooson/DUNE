---
topic: UI test plan input validation
date: 2026-12-06
status: implemented
confidence: high
related_solutions: [docs/solutions/testing/2026-12-05-ui-plan-selection.md]
related_brainstorms: []
---

# Validate UI test plan inputs

## Context

Both UI runners call the same verifier before simulator or xcodebuild work. An array at the JSON root produces a traceback. A string in `skippedTests` is split into characters, so a method in that suite can incorrectly pass preflight.

## Requirements and approach

Validate the JSON structure consumed by the analyzer. Reject malformed blocks with the plan path and field location. Validate matching target filters before the unrestricted-target shortcut. Keep absent and explicitly empty selections distinct.

| File | Change |
|------|--------|
| `scripts/lib/verify-ui-test-log.py` | Validate target entries and filter arrays |
| `scripts/tests/test_ui_test_runner.py` | Cover malformed plans at the CLI boundary |
| `docs/solutions/testing/2026-12-06-ui-plan-schema.md` | Record the regression and replay command |

## Steps and verification

1. Add fixtures for structural errors and malformed selected or skipped arrays. Expect exit 1, a field diagnostic and no traceback. Reproduce against the baseline.
2. Add validation before selection and run the verifier and both runner fixture suites. Check all repository UI plans using their respective targets. Verify iOS dry-run, Bash syntax, parity and diff.
3. Run the UI planner against main. The change affects CLI preflight and its fixtures.

## Edge cases and risks

- Empty arrays and missing optional filters must retain their existing semantics.
- A valid block must not hide a malformed filter in another matching target block.
- Limit validation to target identity and fields the verifier consumes. Existing iOS and Watch plans provide positive compatibility coverage.
