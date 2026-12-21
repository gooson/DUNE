---
topic: Astra workout medal collection
date: 2026-12-21
status: implemented
confidence: high
related_solutions:
  - architecture/2026-12-21-unified-badge-collection-and-sharing.md
  - architecture/2026-03-29-badge-unlock-logic-connection.md
related_brainstorms:
  - 2026-12-15-social-share-cards.md
---
# Astra workout medal collection

## Context and requirements

The approved Astra board (`workout-medal-redesign/index.html`, `goals.png`, `sports.png`) presents 16 unique cumulative achievements and nine original sport medallion faces with metric plaques. Apply these assets across the collection, detail, award reveal, Activity reward gallery, and share posters. Keep the existing badge identities and history recovery. A current best (e.g. 15 km) must be distinct from the first award value (e.g. 4.46 km). Show available winning-workout measurements, including stair floors and the source of any estimate. Keep seasonal awards and their annual/region-specific art available within the existing collection and share flows.

## Approach

- Extract the transparent approved original artwork into individually named asset sets, with a shared SwiftUI artwork renderer. The 16 goal IDs map one-to-one. All sport enum cases map deliberately into the nine approved visual families; the text plaque identifies the metric or milestone threshold. A legacy unknown key has a compatible generic face.
- Use existing stable award identifiers, display formatting, progress and receipt dates. Preserve first award separately. Carry optional actual workout context through history projection; show absent values only when there is supporting evidence.
- Place the current value and title with prominent visual hierarchy, separate first achievement, and retain the filter/lock/share navigation. Keep theme-aware surfaces, adaptive layout and accessibility.
- Render share from the same artwork and frozen visible earned metric. Remove workout identity and other raw context from the share snapshot, honor the existing date toggle and output sizes, and ensure locked awards are excluded.

## Affected components and steps

| Step | Files | Verification |
| --- | --- | --- |
| Asset library and renderer | Asset catalog, WorkoutBadgeRevealView, collection artwork, Activity reward gallery | Inspect 25 original cuts and mappings, test definition coverage |
| Record context | PersonalRecord, WorkoutBadgeHistoryRecovery, relevant tests | Test current winner, earliest receipt, missing and stair records |
| Collection and details | SeasonalMissionHubView, entry card via shared artwork | iPad collection filters, cumulative goal, current record and stair fallback |
| Sharing | BadgeCollectionShare, relevant tests | Individual and collection previews, dates, story/feed sizes, earned-only |
| Actual UI evidence | UnifiedBadgeCollectionUITests and actual design map | Isolated iPad Pro 13-inch M5; native screenshots of all affected states; targeted unit/UI scripts |

## Edge cases

- Legacy missing receipt/value and unknown keys remain visible. Display existing verified workout context with explicit labels, including estimated floors. No new award or unlock operation is introduced.
- Sport variants use their relevant family and actual metric plate. Goals with unavailable history display the established unavailable state. Locked art is muted, but the artwork and target remain identifiable.
- Share date off hides all dates; the image contains only the visible award metric, never workout identifiers or unrelated health context.
- Physical HealthKit account data cannot be inferred from simulator fixtures. The targeted iPad XCTest evidence validates seeded time, distance, stairs, recovery and actual UI; account sync is established by the existing production history path.

## Validation

Use the standard worktree-isolated UI runner after user authorization. Target affected collection, detail and share selectors, Activity medal entry/reward gallery and reveal coverage when available. Review asset cuts and native screenshot legibility. Execute related unit tests and the build through the standard scripts; reuse UI build evidence according to Codex compatibility rules. No user-requested mandatory remote CI beyond applicable protected-branch checks. Regular merge only after actual iPad passes.
