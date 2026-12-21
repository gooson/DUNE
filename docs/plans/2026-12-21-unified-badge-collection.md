---
topic: Unified badge collection
date: 2026-12-21
status: implemented
confidence: high
related_solutions: [2026-12-20-seasonal-mission-calendar-and-immutable-awards]
related_brainstorms: [2026-03-28-personal-record-overhaul]
---

# Implementation Plan: Unified badge collection

## Context

The approved Astra prototype joins existing workout rewards and seasonal badges in a single collection. The current seasonal hub is routed from Today, Activity and Life; Activity's Personal Records trophy case shows only the 16 cumulative definitions. `PersonalRecordStore` retains the exact unlocked keys, capped history and signatures, but legacy keys may lack immutable dates or values. Seasonal receipts already preserve their issued edition and artwork.

## Requirements

- Extend the existing tab-owned navigation with collection and active-mission entry actions; Personal Records links to the workout section. All defaults to earned badges, newest verified date first, with undated legacy items visible.
- The workout section lists every earned activity PR and milestone key and all 16 cumulative definitions, with earned/locked filters. No repeated PR unlocks or invented milestone tiers. Unknown legacy keys remain visible. Detail shows the original type, activity, condition and verified date/value when available.
- The seasonal section retains current World/Country, interest, year, status and detail behavior; annual edition identity stays scoped to seasonal events.
- New workout unlock metadata is persisted independently of capped event history and remains portable in existing backup preferences. Legacy dates are reconstructed only from exact provable unlock events; unknowns remain explicitly undated. Do not change points, level, award eligibility or existing unlock keys.
- Reuse the gold medal and category icon treatment; keep DUNE themes and localized EN/KO/JA labels, use adaptive grid and accessible controls.

## Approach

Keep the current reward state as the authority and add optional award receipts in the same atomic Codable state. Normalize legacy keys to display entries without creating new rewards; merge compatible metadata in backup, preserve conflicts for review. Reuse existing seasonal hub internals and navigation ownership. The unified collection reads shared workout state on appearance/refresh and after changes; avoid coupling archive opening to HealthKit availability.

| File | Change |
|---|---|
| `DUNE/Domain/Models/PersonalRecord.swift`, `WorkoutActivityType.swift` | Typed collection entries and legacy key interpretation |
| `DUNE/Data/Persistence/PersonalRecordStore.swift`, `AppOwnedBackup.swift` | Readable collection snapshot and immutable receipt persistence/backup validation |
| `DUNE/Presentation/Life/SeasonalMissionHubView.swift`, `SeasonalMissionEntryCardView.swift`, new workout collection views | Unified entry, filter, list and detail |
| `DUNE/Presentation/Dashboard/WorkoutBadgeRevealView.swift` | Reuse static existing medal artwork |
| `DUNE/App/ContentView.swift`, Activity/Life/Dashboard root and PersonalRecords | Route ownership and collection entry points |
| Shared string catalog, test seeder, focused tests, design maps | Localization, regression, actual and proposal evidence |

## Steps and verification

1. Build immutable workout receipt read/write and migration against the existing unlocked key set, including exact per-key event matching, capped history, unknown IDs, repeat PR, backup read/restore and metadata conflict behavior. Unit tests cover these invariants.
2. Implement three collection sections and activity/cumulative detail, reuse the seasonal grid and medal surface. Preserve compact and regular layout; default all, direct active row and PR link scope, status filters, country, 2027/2028.
3. Localize, seed synthetic old/dated/new awards, and run focused unit tests for PersonalRecordStore, workout collection, seasonal model and backup. Verify exact UI routes and presence of earned undated, dated and seasonal items; workout filter, detail, date/year scope, deep link and seasonal continuity. Use owned background iPhone and iPad plus Duo folded/unfolded where impacted; Watch UI unchanged. Capture the resulting screens, update actual design map and mark separate prototype.
4. Review security, performance, architecture, data integrity, simplicity and app quality; resolve blockers, document solution, commit, attach PR and regular merge after scoped gates. Optional remote CI not a user-required wait.

## Edge and risk cases

- Unknown or malformed legacy key must remain a visible generic earned badge without guessed source/date; keys are stable and deduplicated.
- Legacy grouped PR event cannot prove every credited type was unlocked together: record date only when unambiguous. Current best date is never used as first award date.
- New repeated PR or later changes cannot replace an issued receipt. Existing backups without metadata decode successfully; receipts are validated, retained and must not vanish in restore.
- No workout records, HealthKit denial, seasonal catalog year boundary, locked targets and large accessible text. No fabricated records in production; fixture only under DEBUG UI launch configuration.

## User-approved sharing extension

During implementation the user requested sharing. Add a native Share control in the collection and earned details, including country and year scope, using `ShareImageSheet` and a frozen badge poster. An individual poster uses the original medal prominently. Collection posters show up to six recent earned badges in Feed, nine in Story, and display the full count and remaining count. Locked items are excluded. The existing theme, light/dark and Feed/Story controls remain available; dates are off by default and an unknown individual award date never becomes a guessed value. The sheet shares an image after the user's system share action; no raw workout records or identifiers are rendered.

Verify the share renderer at the two output resolutions, date opt-in and unknown, locked filtering, representative limits and empty collection. At UI level verify the collection, workout detail and seasonal detail preview routes, format/date change and close, without sending to external recipients. Preserve share previews in the actual design map.

Final verification: 76 unique core tests and 30 share tests passed. iPhone 8, iPad 4, Duo folded 4 and unfolded 4 final UI cases passed. The actual design map contains 95 source-linked captures. Duo elapsed posture is documented via active LCD/LCD-1 readback; numeric hinge readback is unavailable on this SDK. Physical recipient delivery was not tested.
