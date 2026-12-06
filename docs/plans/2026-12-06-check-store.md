---
topic: Legacy verification store errors
date: 2026-12-06
status: implemented
confidence: high
related_solutions:
  - docs/solutions/testing/2026-12-06-check-git-errors.md
related_brainstorms: []
---

# Implementation Plan: Legacy verification store errors

## Context

An isolated Git checkout with a regular file at `.codex-checks` reproduces an uncaught `FileExistsError` in `codex-check.py run`. A directory at the per-check lock path also prevents the launch. These failures occur before the verification command starts.

The latest confirmed base is `9861946c0`. The open Today timeline draft and the Duo release-detail issue affect app screens and require separate device validation. The receipt setup failure has a host reproduction and a focused regression test. The existing pipeline already reports its own setup errors.

## Requirements

Return exit 1 and print a concise diagnostic identifying the filesystem error. Keep conflicting paths intact and prevent the verification command from starting. Preserve lock acquisition, receipt format, and child status behavior.

## Approach

Catch filesystem errors at the legacy run boundary and reuse its existing `verification failed:` diagnostic. Handling only a recognizable path type would miss permission and lock open errors.

## Affected Files

| File | Change |
|------|--------|
| `scripts/codex-check.py` | Handle filesystem failures at the run boundary. |
| `scripts/tests/test-codex-check.py` | Verify store and lock path collisions in disposable Git fixtures. |

## Implementation and Testing

1. Reproduce a store file and a lock directory that prevent the child from writing a marker.
2. Verify both cases return exit 1, report the path, preserve the fixture, and allow a successful run and check after the obstruction is removed.
3. Run the legacy receipt suite, snapshot consumer suite, and Codex parity check. Confirm the UI planner classifies the diff as tooling. The host suite has a 120-second deadline.

## Risks and Edge Cases

| Case | Handling |
|------|----------|
| Existing lock contention | Preserve the existing blocking lock. |
| Existing store symlink | Preserve the existing rejection. |
| Child failure | Keep its status and recorded output. |
| Obstruction cannot be removed | Return failure and preserve the conflicting path for inspection. |

Confidence is high because both failure paths can be isolated without Xcode or simulator changes.
