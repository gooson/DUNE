---
topic: Dashboard assets per response
date: 2026-12-06
status: approved
confidence: high
related_solutions:
  - docs/solutions/general/2026-10-31-offline-html-dashboard.md
related_brainstorms: []
---

# Implementation Plan — Dashboard assets per response

## Context

The local docs server reloads the protection config and UX script for every
embedded document. The Cardio Atlas design page reads each file twice in a
single response. The same configuration applies to the parent and its embedded
documents.

## Requirements

- Build the injected HTML once per response, read current assets on the next
  response, and retain the output bytes.

## Approach

Prepare the shared HTML before recursion. A process-wide cache would require
invalidation when editing assets locally.

## Affected Files

| File | Change |
| --- | --- |
| `scripts/serve-docs-dashboard.py` | Reuse the response's injected HTML |
| `scripts/tests/test_serve_docs_dashboard.py` | Count asset reads across nested documents and consecutive responses |

## Implementation Steps

1. Count path reads for nested document fixtures and reproduce the duplicate.
2. Prepare the injected HTML in the entry point and reuse the existing recursion.
3. Run server and dashboard builder contracts, compare response bytes for tracked
   design HTML, and check parity.

## Edge Cases and Risks

| Case | Handling |
| --- | --- |
| Previously decorated document | Retain the marker guard |
| Nested depth, escaping, CSP, and sandbox | Retain transformation logic and compare response bytes |
| Asset edits or different paths | Read and configure assets per response |

## Testing Strategy

Run `python3 -B -m unittest scripts.tests.test_serve_docs_dashboard scripts.tests.test_build_docs_dashboard`.
Compare the two implementations across tracked design HTML using identical
styles, bridge, and origin. Inspect the native UI plan from the changed files.

## Confidence Assessment

High. The recursive inputs and handler call site are local, and the response
bodies can be compared directly.
