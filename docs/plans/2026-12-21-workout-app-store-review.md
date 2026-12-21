---
topic: workout-app-store-review
date: 2026-12-21
status: implemented
confidence: medium
related_solutions:
  - docs/solutions/general/2026-11-07-workout-completion-w10.md
  - docs/solutions/testing/2026-03-08-e2e-phase3-activity-exercise-regression-hardening.md
---

# Workout App Store review request

## Context

The approved [rating request prototype](../design/layout-map/app-store-rating-proposal.html) requests the native StoreKit rating dialog once per version after the third locally saved, user-completed workout. Wait two seconds after the outer workout presentation closes. The App Store decides whether to show the dialog. The 1.3.0 English store metadata was already saved and verified separately.

## Requirements and approach

- Persist the completed-session threshold and last requested marketing version locally. Count a single/compound/template session once, only when local save succeeds. Imported, synchronized, cancelled and intermediate template records do not trigger a request. Cardio and connected-equipment workouts use their existing committed-record callbacks.
- Leave effort, notes, saved results, sharing, and normal dismissal paths unchanged. Begin the two-second delay from the outer presentation dismissal or compound navigation return. The presenter's own foreground key window and unchanged visible destination are required. Cancel on new interaction or scene deactivation, and do not spend the opportunity when cancelled. Record the version immediately before calling `AppStore.requestReview(in:)`, including cases where StoreKit suppresses its dialog.
- Normal UI suites suppress requests; an explicit opt-in UI test uses the same policy and StoreKit call. Never select or submit a real rating.
- Use the existing callback ownership and explicit SwiftData save on compound sessions. A global query of workout records would include imports and multiple records from one template. A custom rating screen would violate the approved system-dialog design.

## Affected files

| File | Change |
|---|---|
| `DUNE/Presentation/Shared/WorkoutReviewRequester.swift` | Local policy, completion flow, cancellable delay and system request |
| `DUNE/Presentation/Activity/ActivityView.swift`, `DUNE/Presentation/Exercise/ExerciseView.swift`, `DUNE/Presentation/Activity/WorkoutMenuView.swift` | Record successful session and schedule only from outer dismissal |
| `DUNE/Presentation/Exercise/CompoundWorkoutView.swift` | Explicit durable save and completion callback |
| `DUNETests/WorkoutReviewRequesterTests.swift` | Threshold, version, deduplication and cancellation policy |
| `DUNEUITests/Full/ActivityExerciseRegressionTests.swift` | Native review UI through production workout path |
| `DUNE/DUNE.xcodeproj/project.pbxproj` | Register new Swift files through XcodeGen |
| `docs/design/layout-map`, `docs/design/phone-design-map/actual`, `docs/releases/store-1.3.0` | Approved prototype, observed actual prompt evidence, release metadata source |

## Steps and verification

1. Implement local review policy and lightweight presentation coordinator. Test first two workouts, third, later version, duplicate save callbacks, cancellation before requesting and persistence read-back.
2. Wire real outer workout presenters, not the completion sheet, including template final save and cardio. Check successful/failed save boundaries and compound multi-record semantics.
3. Exercise the actual native prompt in debug on an owned simulator through the normal workout entry and Save/Done route. Assert the pre-threshold, completion sheet and prompt dismissal states, capture the native overlay without rating submission. Use targeted relevant XCTest selectors, reuse compiled evidence, and record any device paths not verifiable.
4. Register actual capture and source in the design map, document the solution and run review/ship gates. No App Store submission is part of the PR.

## Risks and edge cases

| Risk | Handling |
|---|---|
| Duplicate record callback | One completion per outer flow; count capped at threshold |
| User changes task or scene | Cancel pending task on touch, scene change or visible controller change |
| OS suppresses a prompt | Persist attempt only at call; do not infer ratings or show custom fallback |
| Multi-window | Bind the review flow to its actual presenting window and cancel only that window's pending request |
| Compound fails to persist | Roll back only inserted records; no eligibility |
| TestFlight | StoreKit does not promise developer prompt there; debug native dialog is the live UI verification |

Apple: https://developer.apple.com/documentation/storekit/requesting-app-store-reviews
