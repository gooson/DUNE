# Recalculate existing 5K league workouts

## Scope

Re-read distance evidence for completed indoor and outdoor runs in the active league occurrence, including the December 22 preseason. Keep the current consent and submission receipt flow.

## Implementation

- `CompetitionEvidenceService.swift`: expand linked condensed HealthKit quantity series, accepting only attributable, non-manual distance evidence.
- `CompetitionScoreCalculator.swift`: combine verified nonoverlapping intervals from one workout, count real elapsed gaps and recorded pauses, and retain distance, time and pace validation.
- `CompetitionScoreCalculatorTests.swift`, `CompetitionEvidenceServiceTests.swift`, `CompetitionModelTests.swift`: cover next-day 15 km recovery, missing attribution, unknown pauses, impossible activity duration, and automatic submission on relaunch.

## Verification and risks

Run focused scoring, evidence and model tests, including week boundaries, no duplicate distance, no fabricated distance and no duplicated publication. Check the HealthKit series API against the iOS SDK. User-specific raw samples and a live Game Center submission require access to the actual authorized iPhone.
