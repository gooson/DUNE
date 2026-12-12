---
tags: [sleep, healthkit, timeline, user-notifications, calendar, duo]
category: architecture
date: 2026-12-13
severity: important
related_files:
  - DUNE/Data/HealthKit/SleepQueryService.swift
  - DUNE/Domain/Models/NightSleepTimeline.swift
  - DUNE/Domain/Models/NightlyBedtimePlan.swift
  - DUNE/Data/Services/NightlyBedtimeReminder.swift
  - DUNE/Presentation/Sleep/NightSleepDetailView.swift
  - DUNE/Presentation/Sleep/NightlyBedtimePlanView.swift
related_solutions:
  - docs/solutions/healthkit/2026-12-05-wellness-sleep-source-intervals.md
  - docs/solutions/general/2026-03-12-bedtime-reminder-post-auth-refresh.md
---

# Preserve sleep measurement and bedtime plan evidence across the same flow

## Problem

Wellness already shows a recent sleep total and a sleep-quality prediction. The duration detail and bedtime reminder serve different purposes. The existing chart did not let users inspect the accepted source and duration of one overnight interval. A plan based on a wake goal also needs distinct reminder timing and a verifiable scheduled state.

### Symptoms

- An uncovered interval can appear similar to unclassified sleep or recorded wakefulness.
- Screen state can become stale after HealthKit receives a record on the same wake day.
- Summaries can disagree when UI fixtures own different values for the same night.
- A reminder can be shown as active even if its scheduled date differs from the displayed draft.

### Root cause

The earlier stage display lacked a source-preserving, non-overlapping timeline model for selection. Its nearby summary data and existing bedtime scheduler were backed by different concepts and lifecycle events.

## Solution

| Area | Behavior |
|---|---|
| HealthKit | Keep the accepted sample's source when splitting and deduplicating intervals. |
| Last-night timeline | Count each accepted minute once. Keep measured awake, unclassified sleep and gaps distinct. Choose the primary episode within the wake day and exclude awake bookends. |
| Wellness navigation | Preserve the existing metric and quality prediction destinations, and connect the new last-night and tonight pages through ordinary push navigation. |
| Bedtime calculation | Resolve the next calendar day's local wake time, then subtract elapsed minutes. The editable sleep goal controls duration. Observed sleep and debt provide context. |
| Reminder | Schedule a dedicated one-off request for the computed instant. Read the pending date back from the notification center. Use the observed pending request for the on/off state. |
| Screen refresh | Invalidate the request on foreground activation and relevant calendar changes. Ignore late results for replaced requests and retain a selection when the interval is still available. |

The displayed sleep total sums accepted sleep intervals including unclassified sleep. An empty interval has no recording source. The first viewport and accessible menu use the same interval identifiers. The earlier average-bedtime and Watch notification paths remain managed under Settings.

## Prevention

- Keep mocked summary totals and detailed timing in the same fixture. Verify the date, interval sum, accepted source and unrecorded gap with one data set.
- Verify the reminder's permissions, calendar target, expired time, scheduled date and removal separately from its timing preview.
- Confirm the notification readback and the visible result after a schedule change. Do not use the presence of a preferences value as evidence of a local notification request.
- Use the platform back control's accessible identifier on Duo. The native floating button can sit outside the navigation bar.
- Check the active Duo display before and after XCTest. When XCTest's internal display image is black, hold the exact view and capture the active guest panel. Match the native dimensions and inspect the PNG.

## Lessons learned

A planned bedtime and an existing bedtime notification may share vocabulary while relying on different data. Treat the proposed timing and the actual pending request as separate states with a precise transition between them. Device screenshots are verification evidence only after an actual image, state, device and test have been checked together.

The existing navigation, sleep data, and verification rules already cover the reusable behaviors. No project-wide rule changes are needed.
