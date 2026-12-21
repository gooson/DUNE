---
topic: app-store-rating-expansion
date: 2026-12-21
status: implemented
confidence: high
related_solutions:
  - docs/solutions/testing/2026-12-21-workout-storekit-review-request.md
related_brainstorms: []
---

# App Store rating entrypoint expansion

## Context

The user approved the [Astra prototype](../design/layout-map/app-store-rating-expansion-proposal.html) and requested implementation, actual system-dialog verification on dedicated iPhone, iPad and Duo folded/unfolded simulators, and regular merge. Preserve the existing workout path and the previously stored version claim.

## Requirements

- Today: after opening the actual condition detail on five different usage days and returning to Today.
- Life: after successful manual Quick Journal save on three different usage days (including explicit not-done record; exclude unrecorded, cancel, failed save and automatic logs).
- Wellness: after viewing Last Night's Sleep with data on three different usage days and returning to Wellness.
- Each automatic route uses the existing two-second idle wait, scene/window ownership, touch and navigation/scene cancellation and one shared version claim. No scoring or health-value filtering. Count at most once per local calendar day per source. After a canceled attempt, the next distinct qualifying day may retry. Keep existing workout count and version keys.
- Settings About: localized Rate DUNE row between What's New and Version, using the App Store write-review deep link (App Store ID 6759668686), independent of the automatic budget.
- Native development StoreKit is invoked by the actual app. Tests use DEBUG-only seeds of preceding distinct days, then exercise the regular app path.

## Approach and affected files

| Files | Change |
| --- | --- |
| WorkoutReviewRequester.swift, WorkoutReviewRequesterTests.swift | Generalize policy and flow to named sources; preserve existing defaults and workout entry points; unit coverage for threshold, distinct-day persistence, cancellation, cross-source claim, migration and disabled mode. |
| DashboardView.swift, WellnessView.swift, ContentView.swift if required | Capture detail visit and schedule on root return; use actual tab/path visibility. |
| LifeView.swift | Count successful manual Quick Journal save with a nonempty record, schedule after sheet dismissal. |
| SettingsDetailView.swift, Shared/Resources/Localizable.xcstrings | Rate DUNE deep link; en/ko/ja strings. |
| DUNEUITests | Targeted independent cases for native system dialogs, shared limit and Settings manual flow. |
| docs/design/layout-map and phone-design-map | Preserve approved interactive design and capture passing actual native requests for affected profiles. |

Reuse the existing scene-specific requester rather than multiple independent prompts. Use separate source day sets and a single legacy version claim; do not count visits from another source toward the threshold. Only successful qualifying user actions schedule requests.

## Verification

1. Read existing workout solution and Apple [StoreKit documentation](https://developer.apple.com/documentation/storekit/requesting-app-store-reviews); the OS decides display; development mode permits real native display. Manual action uses product link with action=write-review.
2. Targeted WorkoutReviewRequesterTests including legacy workout tests and new daily policy tests.
3. Dedicated native UI selectors on iPhone 17, iPad Pro 13-inch, Duo folded and unfolded. Each new automatic route shows actual five-star system dialog, dismisses, checks destination/root. Cover cross-route same-version suppression and Settings row/handoff using safe simulator verification. Verify Duo display IDs before and after. Actual captures and evidence accompany map.
4. Scope local verification to feature tests; avoid full suites or repeated builds. Reuse valid evidence after docs-only changes. No real rating submitted. Read-only multi-perspective review and regular SHA-fixed merge.

## Edge cases and risks

| Risk | Mitigation |
|---|---|
| Detail disappearance also triggered by child presentation or tab switch | Schedule only on actual return to active root; cancel pending on tab switch/background. |
| Empty sleep, failed save, stale record, same-day repeat | Only qualifying detail data or committed record, separate day keys. |
| Date/time zone changes, relaunch, legacy defaults | Use local Gregorian day identifier, persist distinct keys; retain version and count. |
| Two sources complete together or another window interacts | Main-actor shared requester and claim at invocation; one pending request. |
| Simulator system locale differs from app | Native five-star AX and localized dismiss label; capture actual window. |
| App Store manual link in simulator | Verify row and exact URL at the open boundary; do not submit or claim production App Store transaction. |
