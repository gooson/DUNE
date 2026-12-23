---
topic: Adaptive notification copy and presentation
date: 2026-12-23
status: implemented
confidence: high
related_solutions:
  - ../solutions/healthkit/background-notification-system.md
  - ../solutions/architecture/2026-03-08-notification-atomicity-and-layer-boundaries.md
  - ../solutions/architecture/2026-12-18-health-trend-alerts.md
  - ../solutions/architecture/2026-12-18-watch-celebration-notifications.md
---
# Implementation Plan: Adaptive notification copy and presentation

## Context

The approved [notification copy board](../design/layout-map/notification-copy-board.html) proposes 28 message families and 161 example situations. Apply situation-based copy to every current production source, with actual measured facts and stable rotation. Existing plan files address earlier isolated alert features, rather than this cross-feature copy contract.

## Requirements

- Produce context-appropriate title/body variations for every alert family, using known date, schedule, measurement, comparison or achievement facts only. Preserve existing opt-in settings, alert thresholds, navigation, deduplication and delivery rules.
- Rotate eligible copy by calendar day or week, stable for retries. Recurring requests use safe time-independent copy. Scheduled snapshots use confirmed data for the scheduled day only. A future day must not inherit stale health measurements.
- Use a single emoji selectively for lifestyle and celebration alerts, text for attention alerts, actual earned badge art or compact confirmed metric cards where supported. Preserve Watch celebration payloads and system privacy choices.
- Keep existing delivered inbox items readable, and retain alert content at delivery. Avoid inventing trend data, history or goals. Existing English/ Korean/ Japanese localization is mandatory.

## Approach and alternatives

Use a deterministic common rotation helper with localized candidates at each real producer. Avoid random per-render selection that would change duplicate signatures or historical items. Direct event producers can safely use real values. Scheduled local notifications have fixed content at scheduling; rewrite future safe variants and update the current date from refresh opportunities. Use bounded future fallback and pending-request capacity checks where multiple requests are necessary. A system scheduled at a fixed time cannot guarantee an application background execution at that time (Apple BackgroundTasks). Preserve the existing valid long-term recurring behavior as much as the platform permits. Use `UNNotificationAttachment` with locally prepared media, plus app inbox rendering from existing typed celebration data; fall back to text if media preparation fails. Do not put otherwise-private trend values in media.

## Affected files

| Files | Description |
|---|---|
| Shared/AdaptiveNotificationCopy.swift, DUNE/project.yml | Common date/period rotation, shared by iOS and Watch |
| DUNE/Domain/UseCases/EvaluateHealthInsightUseCase.swift, DUNE/Data/HealthKit/*Notification*.swift | Health, trend, body composition, and achievement messages from actual facts |
| DUNE/Data/Services/{DailyDigest,CheckInNotification,PostureReminder,CompetitionReminder,BedtimeWatchReminder,NightlyBedtimeReminder}*.swift; DUNE/Presentation/{Life,Sleep}/ relevant reminder code | Scheduled copy and real planned information, preserve schedule identifiers and cancellation |
| DUNEWatch/Managers/WatchPostureMonitor.swift, DUNEWatch/WatchConnectivityManager.swift | Watch event-specific copy |
| DUNE/Data/Services/NotificationServiceImpl.swift, DUNE/Presentation/Dashboard/NotificationHubView.swift | Media attachment and inbox presentation based on validated snapshots |
| Shared/Resources/Localizable.xcstrings, DUNEWatch/Resources/Localizable.xcstrings | EN/KO/JA strings with formatter |
| DUNETests and DUNEWatchTests, targeted DUNEUITests | Rotation, valid facts, scheduling, privacy, dedup, presentation and routing |
| docs/design/layout-map, docs/design/phone-design-map | Approved proposal and actual captures for changed states |

## Implementation steps

1. Implement stable calendar rotation and unit tests; preserve the production event eligibility logic.
2. Apply copy at health, daily goals, rewards, health trends, body composition, and other local alert producers. Use actual available data and optional metadata only when verified. Keep all current alert types.
3. Implement daily summary from dated HealthKit or dashboard inputs and refresh future local requests on eligible app/HealthKit execution, with safe generic fallback and no stale representation. Vary other reminders with schedule context and stable date/period selection; avoid duplicated pending requests.
4. Add attachment/media presentation for validated celebration payloads and correctly rendered compact data cards when supported. Fall back safely to text on failure. Preserve existing Watch and inbox routing and data.
5. Translate all new copy in en/ko/ja, format and check catalogs. Track the approved T11 copy map and actual affected state capture. Document which sample situations require unimplemented source data.
6. Run exact unit classes for producer, scheduling, inbox, Watch and rotation tests, impacted UI via owned simulators, plus final review and ship gates.

## Edge cases and risks

| Case | Handling |
|---|---|
| Repeated observer event or retry | Date selection stable, preserve existing semantic throttling and IDs |
| Partial or stale HealthKit data | Only include dated, verified observations, neutral fallback for unavailable fields |
| Time-zone, DST, midnight | Calendar-based dates and next-trigger computations, no 24-hour arithmetic for day boundaries |
| Scheduled alert updated during an async query | Guard current authorization/settings and scheduling generation, preserve prior pending requests on recoverable failure |
| System pending request cap | Bound repeating/one-off fanout and retain safe ordinary fallback when budget is limited |
| Private metrics | Retain trend preview gating, avoid attaching sensitive health information when hidden |
| Invalid image file | Validate attachment generation and submit a text-only alert if the attachment submission fails; no duplicate inbox item |
| Old inbox records | Optional metadata and existing stored title/body continue to decode and display |

## Verification

- Unit suites for current health and HRV/goal/trend evaluators, existing scheduler suites, new copy/digest/media cases, NotificationInbox/Throttle/Service, Watch reminder and plan paths. Validate changed locale keys and formatter before/after build.
- Actual UI scope: T11 inbox reward/media and digest detail, existing routing tests and capture of changed alert content; Watch relevant changed notification display where available. Use owned simulator selectors and standard deadline. Record unavailable device and actual OS delivery evidence separately.
- Plan UI classifier `scripts/plan-ui-tests.py --base main`, review current main...HEAD diff, then resolve and ship only valid verified head.

## Existing solution and official docs

- Read prior notification atomicity, background delivery, health trend, check-in, bedtime and Watch celebration contracts.
- [UNNotificationAttachment](https://developer.apple.com/documentation/usernotifications/unnotificationattachment), [UNCalendarNotificationTrigger](https://developer.apple.com/documentation/usernotifications/uncalendarnotificationtrigger), [Background strategies](https://developer.apple.com/documentation/backgroundtasks/choosing-background-strategies-for-your-app).

## Implementation and verification results

- Core iOS verification passed 231 tests across 25 suites. Watch passed 22 tests across 3 suites. Final privacy, snapshot and schedule-rejection changes passed 21 selected tests across 5 suites. These counts overlap because the last check targeted the changed logic.
- Final affected UI coverage passed 17 case-device paths: iPhone 6, iPad 3, Duo folded 3, Duo unfolded 3, Watch 2. The iPhone media and accessibility captures use the alignment revision because later changes were confined to the daily digest producer and settings; the final setting capture uses the final production revision. The first iPhone run exposed three problems and they were resolved before the successful rerun.
- [Actual device-state evidence and capture provenance](../design/phone-design-map/actual/adaptive-notification-copy-2026-12-24/index.html) includes 49 original images and the Duo active-display readbacks. The Watch actual simulator system alert was displayed and navigated. Physical-device HealthKit collection, iPhone lock-screen photo presentation, VoiceOver activation and actual app background execution at arbitrary times remain unverified.
- The source includes 166 new shared string keys and 17 Watch-specific keys with English, Korean and Japanese translations. Catalog format/manual extraction checks passed.
- Scope follows the targeted test exception in the Codex adapter. The classifier signaled broad shared changes, so actual producers, scheduling, inbox, and affected UI routes were selected. No full local regression was requested.
- The privacy default is OFF. iOS fixes repeating local notification content at scheduling time; without a later eligible execution, bounded one-time bridges can expire and recurring notifications may repeat their last general variant. See the [solution](../solutions/architecture/2026-12-24-adaptive-notification-copy.md).
