---
topic: Batch unit test selector validation
date: 2026-12-05
status: approved
confidence: high
related_solutions:
  - ../solutions/testing/2026-10-30-unit-test-selection.md
related_brainstorms: []
---

# Implementation Plan: Batch unit test selector validation

## Context

`scripts/test-unit.sh` sends all requested selectors to one Python preflight. The preflight reads the entire target for each selector. On the December 5 baseline, four valid iOS selectors read 263 unique Swift files 1,052 times.

## Requirements

- Read each requested target's source tree once per invocation.
- Retain the existing Swift Testing and XCTest matching, target boundaries, diagnostics for unknown suites and methods, and dry-run argument ordering.

## Approach

Collect the requested suites by target and build each target's method inventory when its first selector is validated. Validate selectors in input order. A full index would parse methods in unrequested suites, while a persistent cache would need to account for edited sources between commands.

## Affected Files

- `scripts/lib/validate-unit-test-selectors.py` indexes requested suites and validates the batch.
- `scripts/tests/test_unit_test_runner.py` checks source reads and preserves CLI coverage for mixed targets.

## Implementation Steps

1. Add a read-count regression using temporary iOS and Watch source roots. Include repeated methods, a suite split across declarations, and the same suite name in both targets.
2. Accumulate test methods for requested suites during one source pass per target, then validate each original selector against that inventory.

## Edge Cases and Risks

- Preserve target isolation, even when both targets define the same suite.
- Preserve methods from each matching declaration. Ignore similarly named declarations with no runnable test methods.
- Report the first unknown suite or method in selector order. Keep existing shell-level syntax checks.
- Preserve source freshness by creating a new inventory for every invocation.

## Testing Strategy

Run the unit runner's Python contracts on the host, inspect an iOS and Watch dry run with repeated selectors, and run Bash syntax, parity, and Git diff checks. This affects host-side selection only. App build and simulator checks are outside the changed path.

## Confidence Assessment

High. The CLI sends the whole batch already, and the existing matcher can supply methods without changing source parsing.
