---
topic: Pipeline phase evidence identity
date: 2026-12-04
status: approved
confidence: high
related_solutions: [docs/solutions/testing/2026-12-04-pipeline-finite-timeout.md]
related_brainstorms: []
---

# Bind pipeline phase decisions to their check runs

## Context

A successful check rerun can replace the receipt behind an older phase decision. With one check ID and identical arguments, the phase goes from passed to stale after an edit, then back to passed after the rerun. The operator has only approved the first receipt.

## Requirements

- Keep a pipeline phase current while its original successful check and repository fingerprint remain valid.
- Require a new phase decision after the check is rerun, even when its ID and arguments are reused.
- Read existing phase records. A legacy decision can remain valid only when the latest matching check completed by the decision time.

## Approach

Store the unique existing check log name when granting a new phase pass. After validating the current receipt with the existing path, hash and fingerprint checks, compare its log name to the recorded one. Legacy records can verify order using the already recorded end and decision times. A readiness decision made today stays bound to the check the operator saw.

Using the check fingerprint alone would retain an older decision after a force-free rerun that produces a distinct receipt for the same content and arguments. Saving another copy of the receipt would duplicate data the check store already owns.

## Affected files

| File | Change |
|---|---|
| scripts/codex-pipeline.py | Record and validate the check log identity for phases |
| scripts/tests/test_codex_pipeline.py | Exercise CLI behavior for current and legacy phase records |

## Implementation steps

1. Reproduce the passed → stale → passed sequence with an isolated Git fixture.
2. Bind new phase records to the existing log identity and verify it when reporting phase status.
3. Cover invalidation, explicit reconfirmation and legacy receipt compatibility.

## Edge cases and risks

| Case | Handling |
|---|---|
| A current check reruns successfully | The check passes and the old phase is stale until recorded again |
| An older record lacks the log identity | Require valid timestamps in the expected order |
| A phase uses a review file or is skipped | Continue to validate that phase using its existing fingerprint contract |

## Testing strategy

Run the pipeline Python contract suite, repository parity check and Git diff checks. The CLI exercise checks both status and report. The change affects the verification tool's local phase state. The UI workflow invokes its Python contract suite and the app has no dependency on the tool.

## Confidence

High. The failure is reproduced on the existing CLI and the tool already records a unique log filename per attempt.
