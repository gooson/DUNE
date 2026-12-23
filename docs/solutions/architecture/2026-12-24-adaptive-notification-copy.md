---
tags: [notifications, healthkit, adaptive-copy, notification-attachments, privacy, scheduling, watchos, localization, dst]
category: architecture
date: 2026-12-24
severity: important
related_files:
  - Shared/AdaptiveNotificationCopy.swift
  - DUNE/Data/Services/DailyDigestScheduler.swift
  - DUNE/Domain/UseCases/AdaptiveDailyDigestCopy.swift
  - DUNE/Data/Services/NotificationPreviewAttachment.swift
  - DUNE/Data/Persistence/NotificationInboxManager.swift
  - DUNE/Presentation/Dashboard/NotificationHubView.swift
  - DUNEWatch/Managers/WatchPostureMonitor.swift
related_solutions:
  - ../healthkit/background-notification-system.md
  - 2026-03-08-notification-atomicity-and-layer-boundaries.md
  - 2026-12-18-health-trend-alerts.md
  - 2026-12-18-watch-celebration-notifications.md
---

# Solution: Contextual notification copy and durable, grounded previews

## Problem

The daily summary and recurring reminders used static text. Important health and achievement messages also repeated the same title even when the underlying facts differed. A repeating calendar notification stores its content when the request is submitted. It cannot query HealthKit or choose new wording at delivery, so an unbounded repeating request containing today's data would eventually advertise stale values.

A second risk appears when a user revokes preview permission during an asynchronous health query. Waiting for the prior query to finish can leave previously scheduled sensitive content pending. An attempted schedule replacement can also lose valid reminders if old requests are removed before its replacement is accepted.

## Solution

| Area | Contract |
| --- | --- |
| Copy | `AdaptiveNotificationCopy` chooses a localized alternative using the civil calendar day or week. Calls, retries and duplicate evaluations within the same period are deterministic. Event-specific logic selects candidates based on verified values and preserves existing delivery thresholds. |
| Daily digest | `AdaptiveDailyDigestCopy` uses fresh date-matched condition, steps, movement and sleep data. The body includes the snapshot time. The default privacy setting excludes values and attachments. A missing, invalid or historical record falls back to a neutral copy. |
| Recurring requests | Seven weekday digest requests rotate general copy. If a current-day private snapshot replaces its weekday recurrence, up to four dated, generic future reminders bridge that weekday until another eligible app/HealthKit refresh. Limited capacity falls back to a single safe daily request. Check-in skips a recorded day with a bounded bridge. Other planned reminders use their actual next time, duration or due date. |
| Privacy and failures | The settings action invalidates the scheduler generation and removes every possible private weekday request synchronously when values are switched off. Disabling the digest removes every owned request. After asynchronous submission, generation and privacy are checked again. A failed replacement keeps the existing general request until its fallback is accepted, and double rejection preserves valid remaining reminders. |
| Media | `NotificationPreviewContent` resolves actual badge awards and validated stored celebration/digest metrics; `NotificationPreviewAttachment` creates one small local image on iOS. If the image cannot be prepared or submitted, the same notification and inbox item are submitted as text. Trend values are never placed in hidden previews. |
| Persistence | A delivered scheduled digest is stored by request identifier plus actual delivery timestamp. Foreground delivery, startup reconciliation and a tap share the same stable occurrence ID. Read/delete operations and old notification records remain durable. |
| Presentation | Inbox cards have aligned full-width surfaces and trailing artwork or numeric previews. Accessibility sizes stack previews below text. News uses the actual featured release title and thumbnail. Badge and metric taps retain their existing detail routes. |
| Watch | Movement, posture and workout-plan alerts reflect confirmed routine/duration or planned adjustment data. Existing typed celebration payloads remain valid. |

### Key code

Use `calendar.startOfDay(for:)` before the day ordinality calculation. Calculating the ordinal on the incoming hour produced inconsistent copy within the same local day during a daylight-saving change.

```swift
let periodStart = cadence == .week
    ? calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? date
    : calendar.startOfDay(for: date)
```

When a private snapshot is not eligible, the daily digest request must carry no preview metadata and use the generic copy. The schedule has no mechanism for recalculating health data at 21:00 unless iOS has granted app execution earlier. The displayed "As of" time makes the provenance explicit.

## Prevention

- Keep the current notification eligibility, throttle and stable routing separate from copy selection. Validate actual input values and date before mentioning them.
- Revoke scheduled private values before awaiting any query; make in-flight writes generation-aware. Check the notification request budget before increasing fanout, share the allocator with competing multi-request producers, and preserve an accepted fallback during retries.
- Never upload or fabricate health-record images. Generate local media from the same typed facts used in the notification and preserve a text submission fallback.
- Verify source strings in English, Korean and Japanese, including single counts, accessibility labels, and settings exposure. Test midnight, daylight saving changes, stale and invalid records, concurrent opt-out, rejection and the original detail route.
- Use actual simulator screenshots for each changed state and identify fixture data explicitly. Retain the confirmed app source revision and XCTest attachment metadata.

## Lessons learned

Scheduled local notifications have fixed content and iOS does not guarantee arbitrary background execution. The app refreshes copy on foreground activity and on supported HealthKit updates. When no eligible refresh occurs for a prolonged time, bounded bridges can expire and other recurring requests may retain their last selected wording. The implementation prioritizes accurate data and does not make a statement about an unseen measurement, rank or health condition.

The copy board enumerates candidate wording for 28 families. Some candidate situations, such as an exact rank change, a prior body-fat/BMI delta or a particular previous-night measurement, require data the corresponding producer may not have. Such alerts only use the facts available at that production entry point; neutral context is used when the factual prerequisite is absent.

An already delivered alert remains a historical snapshot. Older inbox items decode without any new preview field. A digest removed from Notification Center before the app can reconcile cannot be recovered from the OS.

## Release communication

Announcement eligible. The visible change includes varied health and lifestyle alerts, actual achievement art, and optional daily digest figures. Start from Today → Notifications. To include confirmed daily values and a summary image, use Settings → Notifications & Briefing → Other Alerts → Show Daily Digest Values. Device notification preview settings determine whether the content can appear on the Lock Screen.

The approved [copy board](../../design/layout-map/notification-copy-board.html) and [actual screen captures](../../design/phone-design-map/actual/adaptive-notification-copy-2026-12-24/index.html) distinguish the design proposal from real UI screenshots with synthetic fixture data.

## Verification

- iOS 231/231 core tests; Watch 22/22 core tests; final privacy/rotation 21/21 selected tests.
- iPhone 6/6, iPad 3/3, Duo folded 3/3, Duo unfolded 3/3 and Watch 2/2 affected UI cases. iPhone media and maximum Dynamic Type passed on the alignment revision and settings passed on the final production revision. Watch system alert actual presentation and detail navigation passed on the owned watchOS simulator.
- The actual map preserves 49 original screenshots with producer revision, test identifier, device ID, time, dimensions and checksum. Device states and HealthKit records are fixtures. Physical-device delivery and VoiceOver activation remain unverified.
- Final static review found no remaining P1/P2; the [review report](../../reviews/2026-12-24-adaptive-notification-copy.md) records the four resolved findings and the targeted scope.
