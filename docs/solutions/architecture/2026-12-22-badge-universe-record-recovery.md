---
tags: [badges, awards, healthkit, swiftdata, historical-replay, share, ipad]
category: architecture
date: 2026-12-22
severity: important
related_files:
  - DUNE/Domain/UseCases/BadgeUniverseEvaluator.swift
  - DUNE/Domain/UseCases/BadgeUniverseHealthAggregation.swift
  - DUNE/Data/Services/BadgeUniverseWorkoutEvidence.swift
  - DUNE/Data/Services/BadgeUniverseHealthEvidence.swift
  - DUNE/Data/Persistence/BadgeUniverseStore.swift
  - DUNE/Presentation/Life/BadgeUniverseModel.swift
---

# Badge Universe historical record recovery

## Problem

The workout and seasonal collections had different rule identities, evidence coverage and date semantics. A saved threshold crossing can precede a later personal best, and some older cumulative achievements have no original receipt. Health records add partial observations, historical access windows, duplicate sources and changed goals. Replaying a current target or estimated average against old activity can permanently grant an unsupported achievement.

## Solution

- Keep stable catalog rule IDs and annual edition IDs. Preserve a confirmed first award and its source date, move it earlier only on real qualifying evidence, and rebuild the current best separately on each replay.
- Use the existing workout deduplication and deletion tombstones. Extract actual completed strength sets, stairs measurements and associated cardio samples. A workout that is deleted during replay requires a fresh cumulative aggregation before writing the ledger.
- Use closed-day score history, observed sleep stages, explicit intake goals as of the recorded date, body/vital measurements and mindfulness. Bound sleep matching and regularity windows by day, and perform pure aggregation away from the main actor.
- The ledger uses atomic file writes, file protection and backup exclusion. Existing cumulative awards stay accessible and shareable even when the original date or value is unavailable. No source identifiers are rendered into shared posters, and sharing actual health or exercise values is opt-in.
- The collection is accessible from all four tabs; manual pull-to-refresh invokes the shared model from the owning scroll view. New exercise, posture, intake, score and legacy award changes schedule an automatic refresh.
- Conditions without sufficient historical evidence remain explicitly pending. Continuous stair level/incline, workout-zone evidence, historical habit plans, and some exact interval/goal criteria need qualifying records before they can unlock.

## Prevention

- Verify first award and current best independently, including later arrival of an older workout, annual reset and deletion during aggregation.
- Use only associated measured distance samples for timed segments and actual stair metrics for stair targets. Preserve the end of each qualifying observation.
- Under large histories, index dated observations and use bounded rolling windows instead of scanning the previous history for each record.
- Avoid applying an accessibility identifier to a container that overrides the identifiers of child controls. Exercise the actual production navigation and read back values from the detail screen.

## Verification

The initial scoped unit test runs passed (61 and 42 reported tests with overlapping selectors). After review fixes the selected 48 tests across five suites and generic iOS build passed. The latest-main iPad Pro 13-inch (M5), iOS 27.3, native design-capture plan passed all nine BadgeUniverseUITests using synthetic records, including legacy share, manual refresh and pending evidence. The expanded share selector also passed after choosing a different theme, appearance and QR options, and opening and dismissing the native iOS share sheet. [17 captured production screens and individual test IDs](../../design/phone-design-map/actual/badge-universe-2026-12-22/index.html) preserve the source screenshot hashes.

A distinct read-only candidate was installed on a connected iPad Pro 13-inch (M4). The initial contextual Apple Health request did not complete. Following explicit permission, the candidate reconnected to HealthKit and the actual historical workout and health evidence test passed. The separate candidate ledger file was read back successfully, with real workout, sleep, vital and other health series and recorded achievement fields present. The candidate was restarted between two physical detail flows, and the first-earned date/value, current-best date/value, private-default sharing control and share preview were verified for an actual workout and sleep achievement. Existing personal records and the production app were preserved. Private device measurements, dates, identifiers and captures are excluded from the repository.

## Lessons learned

An earned threshold is a durable historical fact only when its input was actually observed. Current best, first award, legacy unknown dates and absent evidence have separate display semantics. UI assertions must verify the accessible controls in the real iPad layout as well as the underlying aggregate.
