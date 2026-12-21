---
tags: [storekit, app-review, workout, sheets, userdefaults, xcuitest, system-locale]
category: testing
date: 2026-12-21
severity: important
related_files:
  - DUNE/Presentation/Shared/WorkoutReviewRequester.swift
  - DUNE/Presentation/Exercise/WorkoutSessionView.swift
  - DUNE/Presentation/Exercise/ExerciseStartView.swift
  - DUNE/Presentation/Exercise/TemplateWorkoutContainerView.swift
  - DUNE/Presentation/Exercise/CompoundWorkoutView.swift
  - DUNEUITests/Full/ActivityExerciseRegressionTests.swift
related_solutions:
  - docs/solutions/testing/2026-03-08-e2e-phase3-activity-exercise-regression-hardening.md
---

# Native StoreKit review request after workout completion

## Problem

A workout can save successfully while its outer preparation sheet remains visible. The first native review test had three persisted completed sessions and no requested-version value. The real failure screenshot showed `ExerciseStartView` still on top, even though the Exercise root existed in the accessibility hierarchy beneath it. The second capture proved the native prompt appeared after fixing dismissal, but the test incorrectly looked for an English system `Not Now` alert button. The simulator's system was Korean and StoreKit exposed a native container with five buttons identified as `star`, a Korean title naming DUNE, and `지금 안 함`.

## Solution

| Change | Reason |
|---|---|
| Outer workout presenters own `WorkoutReviewFlow` | Count locally committed single, cardio, compound or completed template sessions once. Intermediate template records and imports are excluded. |
| `WorkoutReviewRequester` uses presenter window, a cancellable two-second wait, and `AppStore.requestReview(in:)` | Respect the scene, avoid a competing request from another window, and consume one request per marketing version only at invocation. |
| Completion sheet closes using its own binding, then invokes an explicit outer-owner dismissal callback | Return to the real workout origin before scheduling the prompt; avoid treating a navigation pop as an outer sheet dismissal. |
| Native UITest locates five `star` buttons and the actual system-language dismissal label | Assert the real interface independently of the app's forced locale and XCUI alert classification. A DEBUG-only two-completed-session fixture enables focused dismissal/repeat-limit follow-up through normal save. |

## Evidence

Three targeted Swift Testing policy tests passed. In the second real iPhone 17 developer-run capture, the local policy recorded three completed sessions and the requested bundle version `1.2.0`. The actual Korean StoreKit window appeared with DUNE's app icon, title, five stars, and `지금 안 함` on the Exercise list. The original English selector still timed out. [Actual screenshot and source](../../design/phone-design-map/actual/workout-rating-2026-12-21/index.html). No rating was submitted. Apple documents the developer mode display and shipping policy separately: https://developer.apple.com/documentation/storekit/appstore/requestreview(in:)-1q8qs/

## Prevention

- Verify disappearance of nested and outer workout presentations, not merely existence of the screen underneath.
- Verify the request version through local read-back and the actual system screenshot/AX. A native system prompt may use the device language even while the app is forced to English.
- Use actual StoreKit in opted-in development UI tests. Suppress prompts during unrelated tests. The App Store manages customer review display and submissions.

## Lessons Learned

The workout completion and review timing contracts belong to different presentation owners. Persist the successful workout before counting it, then schedule only after the outer owner dismisses. Native rating UI is not guaranteed to be exposed as an XCUI alert and has a separate localization source. The existing SwiftUI and UI test rules cover these findings; no new global rule is necessary.

## Follow-up device verification

The Korean dismissal label was supported and the iPhone dismissal and same-version suppression case passed. That run saved the third and fourth workouts through the app, with two preceding completed sessions seeded. On iPad the floating numeric keyboard obstructed the set-completion control, so the rating-specific test uses the normal increment controls. Independent display/dismissal and existing-version suppression tests avoid the combined XCTest time allowance on large screens. Each case still saves a real workout through the production entry point. The prior version claim is seeded through DEBUG-only test setup for the suppression case.

| Simulator | Native UI | Passed |
| --- | --- | --- |
| iPhone 17 | Third workout, dismissal, relaunch and fourth workout | 1/1 |
| iPad Pro 13-inch (M5) | Native display/dismissal and separate existing-version suppression | 2/2 |
| iPhone Duo folded | Native display/dismissal and separate existing-version suppression | 2/2 |
| iPhone Duo unfolded | Native display/dismissal and separate existing-version suppression | 2/2 |

Official device display readback confirms the exterior LCD in portrait for the folded run and the interior LCD in landscape for the unfolded run, before and after each test. The actual captures, XCTest identifiers, device states, source revisions and hashes are stored in the [design map evidence](../../design/phone-design-map/actual/workout-rating-2026-12-21/evidence.json). No rating was submitted.
