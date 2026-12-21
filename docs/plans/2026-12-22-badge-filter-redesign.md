---
title: Badge collection search and filter redesign
date: 2026-12-22
status: approved
---
# Badge collection search and filter redesign

## Context

The approved Astra board brings the search and a single filter action above recent awards, uses a compact three-medal row, and exposes area, status, and period through a native sheet. The current three simultaneous pickers can wrap on Korean compact widths. The existing badge evaluator and award store remain the source of truth.

## Implementation

- `DUNE/Presentation/Life/BadgeUniverseViews.swift`: retain the existing series matching semantics, move search ahead of recent awards, add clear/search and active filter controls, draft filter selections and apply/reset/cancel, live matching-series count, compact recent awards, and results-only browsing.
- `DUNE/Presentation/Life/SeasonalMissionHubView.swift`: use a capsule scope switch and hide redundant shortcuts; existing workout and anniversary tabs stay accessible. Hide unrelated legacy rows in All while filtering the universe.
- Shared string catalog: localize the new labels in English, Korean and Japanese using the formatter.
- `DUNEUITests/Visual/BadgeUniverseUITests.swift`: verify the Korean dark iPhone flow, search and filter apply/remove/reset, cancel, result match, and capture the three approved states. Update the existing annual picker interaction to use the sheet.
- Update layout map and actual screenshot gallery with the newly captured iPhone states and link the approved concept. No badge data migration or HealthKit change.

## Risks / edge cases

Compact/Dynamic Type widths, empty result, selected-year lifetime semantics, draft cancellation, running search with keyboard open, and existing legacy and seasonal navigation. Counts must reflect all matching series, independent of paging.

## Verification

Run the dedicated iPhone simulator targeted BadgeUniverse redesign selector once. Use that compile and UI receipt, check string catalog format and review the scoped diff. No physical device or full regressions requested. Actual screenshots use synthetic records.
