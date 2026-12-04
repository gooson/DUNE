---
topic: UI runner streaming log integrity
date: 2026-12-04
status: implemented
confidence: high
related_solutions:
  - docs/solutions/testing/2026-10-30-audited-prestart-simulator-lock-deferral.md
  - docs/solutions/testing/2026-12-04-deadline-signal-status.md
related_brainstorms: []
---

# Keep UI test results tied to complete streamed logs

## Context

The iPhone and Watch runners capture only the first status in the
`xcodebuild | tee` pipeline. A partially saved log can already contain
a passing XCTest record and an execution summary, so both runners can
report success after the log writer fails.

## Requirements

- Fail the streaming run when `tee` fails. Preserve the `xcodebuild`
  exit code when it also failed.
- Print both exit codes and the affected log path. Stop before parsing
  a stale or partial file or generating a UI result receipt.
- Preserve successful streaming, successful log capture with a failed Xcode
  command, and existing pre-start lock auditing.

## Approach

Snapshot Bash's `PIPESTATUS` as the first command following the pipeline.
Use its two values in the streaming branch. Shell `pipefail` alone would
prioritize the last failing process and lose the Xcode exit status when both
processes fail. Keep the runner-specific diagnostic with each existing
pipeline to avoid changing how commands are started or locked.

## Affected Files

| File | Description |
|---|---|
| `scripts/test-ui.sh` | iPhone streaming exit handling |
| `scripts/test-watch-ui.sh` | Watch streaming exit handling |
| `scripts/codex-pipeline.py` | Exact source profile for the reviewed iPhone runner revision |
| `scripts/tests/test_ui_test_runner.py` | Both runner contracts with a controlled log writer |
| `scripts/tests/test_codex_pipeline.py` | Existing current and historical lock source contracts |

## Implementation Steps

1. Add an entry-point fixture for complete-looking partial logs and an old log
   left behind when the writer fails before opening the destination.
2. Handle both statuses and add the exact reviewed lock source profile. Profile
   eligibility still requires the existing pre-start lock evidence.
3. Verify success and failure precedence on both platforms, the lock source profile,
   shell syntax, dry-run selectors and Codex/Claude parity.

## Testing Strategy

The runner fixture uses the real entry scripts and parser with fake Xcode,
simulator commands and a controlled writer. Check both failure stages, and
verify successful write and failed Xcode cases with the system `tee`.
Run the relevant Python contracts with the repository deadline wrapper.
The app, selection, launch and simulator logic are outside this change.

## Risks and Edge Cases

| Case | Expected result |
|---|---|
| A passing test and summary precede the write error | Nonzero exit and no result receipt |
| A previous successful log exists when the writer cannot open the file | No report derived from the old file |
| Xcode and tee both fail | The Xcode exit code wins and both codes appear |
| Xcode fails after tee writes successfully | The failed Xcode receipt remains available |
| The iPhone runner bytes change | Keep the exact reviewed profile and existing historical profiles |

## Outcome

Before the fix, all eight failing-writer subcases reproduced a bad outcome.
Four reported success and four wrote a failure receipt from untrusted log
contents. The final contracts cover both platforms and the exact lock audit
profile. App compilation and visual capture are outside the tooling scope.
