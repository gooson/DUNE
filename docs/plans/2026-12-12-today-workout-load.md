---
topic: Today workout load
date: 2026-12-12
status: approved
confidence: medium
related_solutions: [2026-11-03-training-volume-calendar-window-source-alignment]
related_brainstorms: [2026-03-07-activity-tab-hero-first-layout, 2026-03-02-workout-intensity-redesign]
---

# Implementation Plan for Today Workout Load

## Context

Activity shows training readiness and a cumulative training-load chart. The chart uses `TrainingLoadService` with effort, RPE or TRIMP and can store a day with no source as a zero chart bucket. Today needs a separate, auditable comparison with per-workout contributions and coverage. The existing chart retains its established units and callers.

## Approach

- Reuse Activity's shared 28-day workout query and add the first morning of the preceding day required for 28 **completed** baseline dates. Filter the existing exercise mix and weekly-load consumers to their prior window. Capture one reference and calendar. Assign complete sessions to their local start date, including sessions that cross midnight.
- Map workouts and their SwiftData records into one contribution per visible HealthKit identity. Apply the existing exact ID and DUNE legacy type/time deduplication rules, preserve HealthKit intensity when the richer copy is readable, and try linked recorded exertion if heart rate is absent. Retain unlinked actual DUNE entries. Ignore deleted workouts and placeholder-only SwiftData records.
- Use weighted active minutes with a factor from 0 to 1. Stored zone durations take priority when positive coverage reaches 80 percent of active duration. The weighted fraction is normalized by measured coverage, then applied to active minutes. Otherwise use recorded mean heart rate and the existing DUNE five-zone boundaries and default estimated maximum of 190 bpm. If heart rate is absent, use saved effort/RPE divided by ten. Duration without intensity remains visible without a contribution. No daily cap is imposed.
- Count distinct, fully calculable workout days in the last 28 complete local dates. After seven such days, require today's non-calibrating measured readiness and current sleep used by that calculation. Use the median and 75th percentile of daily effort, multiplied by 0.5 + readiness / 200. The multiplier can lower the reference band and cannot move it above the historical upper quartile. Sleep affects the range through readiness once. This is an app-defined fitness estimate.
- Positive evidence of HealthKit visibility comes from a third-party workout returned in the current window or a documented limited-read window covering today. A failed query and an empty reply of unknown visibility have distinct states. Show 0 only for the visible workout set when visibility is observed and today's workout set is empty. A partial sum remains labeled when records or visibility are incomplete. Historical minimum evidence still applies to the records visible in a limited window. Apple reference: https://developer.apple.com/documentation/healthkit/authorizing-access-to-health-data
- Keep the summary on Activity after readiness. Use native Activity pushes for range evidence and per-workout contributions. The evidence page displays missing measurements, limited access, and historical sample progress where applicable.

## Affected files and implementation steps

1. Domain service and targeted unit coverage in `DUNE/Domain/Services/DailyWorkoutLoadService.swift` and `DUNETests/DailyWorkoutLoadServiceTests.swift`. Cover exact dates, source priority, partial/missing/observed empty, readiness, and historical sufficiency.
2. Adapt `WorkoutSummary`, `WorkoutQueryService`, and `ActivityViewModel` with the existing HealthKit and SwiftData query paths. Cover duplicate identities and prove the shared query still serves current consumers.
3. Add Activity route and views, en/ko/ja catalog entries, A01/A22/A23 map entries, and the interactive study. Add the focused end-to-end tests in `DUNEUITests/Full/DailyWorkoutLoadUITests.swift`.
4. Capture actual A01, A22, A23 in the impacted iPhone, iPad and Duo configurations. Register exact build, device and fixture sources in the actual map. Record the outcome in a compound solution and verify the final diff, remote PR and gate.

## Risks and verification

- Verify empty vs hidden HealthKit, incomplete day rejection, native zone coverage, optional duration, local fallback, exact and legacy dedup, and DST boundaries using fixed dates and synthetic fixtures. License and authorization state are never inferred from workout write permissions.
- Run targeted `DUNETests/DailyWorkoutLoadServiceTests` and `DUNETests/ActivityViewModelTests`, checking catalog format before and after building. Run the `DUNEUITests/DailyWorkoutLoadUITests` class on the owned iPhone with iPad and both Duo presentations checked sequentially as applicable. Keep the repository simulator lock, 1200-second targeted budget, and no secondary whole-suite run.
- Unit tests verify arithmetic and inputs. Native XCTest checks navigation and accessibility and exports app screenshots. The HTML uses synthetic values and establishes the visual hierarchy.
