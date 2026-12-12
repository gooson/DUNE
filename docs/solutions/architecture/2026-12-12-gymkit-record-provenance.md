---
tags: [gymkit, healthkit, workout-source, ios, watchos, nfc]
category: architecture
date: 2026-12-12
severity: important
related_files: [DUNE/Data/HealthKit/WorkoutSourceClassifier.swift, DUNE/Data/HealthKit/WorkoutQueryService.swift, DUNE/Domain/Models/HealthMetric.swift, DUNE/Presentation/Exercise/HealthKitWorkoutDetailView.swift]
related_solutions: [docs/solutions/healthkit/flights-climbed-tracking.md]
---

# GymKit proximity detection and saved workout provenance

## Problem

iPhone and Apple Watch can detect a compatible exercise machine even when the user has not opened DUNE. A workout's ordinary heart rate, distance or floor count can travel through Apple Health after the workout. Those measurements alone do not establish which machine supplied them, and a saved workout cannot describe the current pairing state.

## Solution

Keep the iOS Fitness and watchOS Workout pairing flows in Apple's system. Link from the iPhone and Watch workout menus to the correct reader, start and finish instructions. In the existing HealthKit workout conversion, require an Apple source bundle and positive finite quantity under at least one documented GymKit machine metadata key. Check the units before converting the quantity. Pass optional positive evidence to W28 and leave old Codable records readable.

## Prevention

- Keep the near-reader prompt, successful pairing, and saved workout as distinct observations.
- Preserve the exercise metrics when GymKit origin cannot be established. A floor count and an indoor workout flag are insufficient to assert GymKit provenance.
- Review an authorized read-only sample from a supported physical machine before widening the classification or claiming hardware coverage. Exercise both iPhone and Watch recording routes.
- Verify both badge presence and absence in the app with seeded records. Use a separate metadata conversion test for evidence validity and backward compatibility.

## Lessons learned

GymKit machine metadata is available through a completed HealthKit workout. The documented presence of that metadata is separate from App Store APIs for an active connection and from the user's actual machine output. This implementation keeps the existing Apple Health observer instead of adding a parallel polling or device ownership path.

[Apple GymKit metadata](https://developer.apple.com/documentation/healthkit/workout-metadata-keys) · [iPhone Fitness guide](https://support.apple.com/ko-kr/guide/iphone/ajr140mppfx5/ios) · [Apple Watch guide](https://support.apple.com/ko-kr/guide/watch/apd15b0268fd/27/watchos/27)
