---
topic: ui-log-preserve
date: 2026-12-06
status: approved
confidence: high
related_solutions:
  - docs/solutions/testing/2026-12-04-ui-log-records.md
related_brainstorms: []
---

# Preserve UI test logs during receipt generation

## Context and requirements

The shared verifier can replace its XCTest input log with its JSON receipt when both arguments identify the same file. Reject the collision before creating a receipt. Keep the standard iOS and Watch output at their existing separate destination.

## Implementation

| File | Change |
| --- | --- |
| scripts/lib/verify-ui-test-log.py | Check the input and output file identities before processing a log with a requested receipt. |
| scripts/tests/test_ui_test_runner.py | Exercise an identical path, filesystem aliases, and a separate receipt through the CLI. |

Check file identity for existing paths. Compare resolved paths when either file is missing so a shared missing path stays absent. The common CLI boundary covers both platforms and standalone verification.

## Verification and risks

Reproduce the overwrite on the baseline. Check that a collision returns failure and preserves the source bytes and any alias entries. Run the related log and runner contracts for successful and failed receipts, shell syntax, iOS dry-run, and Codex/Claude parity. This change affects host-side evidence generation. App and device flows are outside the verification scope.
