---
title: Recover existing running workouts for the 5K league
category: general
date: 2026-12-23
---

# Recover existing running workouts for the 5K league

HealthKit can condense older workout quantity samples into series. Reading only the parent quantities loses the original time resolution required for a rolling 5 km. The previous scorer also split attempts at gaps greater than 10 ms and required the exact location of all pauses.

Use the original [HealthKit quantity series](https://developer.apple.com/documentation/healthkit/accessing-condensed-workout-samples) for workout-linked distance parents. Attribute each parent before expanding it. Allow missing optional sample attribution when the linked source matches, and reject manual or contradictory attribution. Accumulate disjoint measured intervals within the run and league window. Charge the full elapsed time, including gaps and unlocated pauses, without adding distance for those gaps. Impossible speeds and inconsistent active durations remain ineligible.

The existing participant refresh reads the entire active league occurrence. It can recover yesterday's result after relaunch and submit it using the saved consent. No workout migration or HealthKit write is necessary.

The regression covers a preseason 15 km workout with seven gap durations, previous-day recovery, overlap handling, source validation and receipt deduplication. The user's actual raw workout samples and Game Center account submission require separate physical-device verification.
