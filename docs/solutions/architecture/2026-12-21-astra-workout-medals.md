---
tags: [swiftui, workout-badges, assets, personal-records, history-recovery, sharing, ipad]
category: architecture
date: 2026-12-21
severity: important
related_files:
  - DUNE/Presentation/Dashboard/WorkoutBadgeRevealView.swift
  - DUNE/Presentation/Life/SeasonalMissionHubView.swift
  - DUNE/Presentation/Life/BadgeCollectionShare.swift
  - DUNE/Domain/UseCases/WorkoutBadgeHistoryRecovery.swift
related_solutions:
  - 2026-12-21-unified-badge-collection-and-sharing.md
---
# Solution: Approved medal art and accurate workout record details

## Problem

The unified collection displayed generic cumulative goal circles and identical sport medal faces. The first awarded value and the latest best record were distinct in the data, but artwork and image sharing did not convey the complete current record or supporting measurements.

## Solution

| Component | Change |
| --- | --- |
| Artwork | Preserve 16 approved original cumulative medallions and nine sport faces as transparent assets. Map goal keys and sport families to artwork once, with the recorded metric or milestone engraved on a separate plaque. Use the same renderer in collection tiles, details, reveal and Activity trophy gallery. |
| Record context | Attach optional, measured workout context to the current record only for the matching winning workout. Preserve the immutable first receipt and reward evaluation. Keep recent stair context clearly labeled when the original metric is absent. |
| Detail | Keep the latest best value prominent; display original first value when different, goal progress, measured stair floors/level and available supporting workout context. Adapt to regular-width iPad and accessibility sizes. |
| Share | Freeze formatted visible values and dates, with no workout identity or raw supporting context. Use the same artwork. Honor date opt-in, theme/appearance and feed/story sizing. |

## Prevention

- Validate every cumulative definition and every sport enum case against a bundled asset. Validate medal thresholds using the stored milestone rule, including locked entries with no award.
- Never borrow missing measurements from a different workout. An updated or missing primary measurement cannot rewrite the retained winner's context. Exercise the 15 km current and 4.46 km first receipt regression explicitly.
- Capture both current and earliest values, stair fallback with floor provenance, locked goal and sharing at the actual iPad entry points. Exercise system sharing without sending to a destination.
- Keep seasonal edition artwork and existing unlock keys separate from workout art mapping.

## Lessons Learned

Render the award's artwork from stable collection identity and the display metrics from the current evidence projection. Use a frozen share snapshot so later history refreshes do not alter the user's selected image. Label actual current record context and recent fallback as separate workout evidence.
