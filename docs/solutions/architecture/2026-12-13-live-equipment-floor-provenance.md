---
tags: [bluetooth, ftms, gymkit, healthkit, watch-connectivity, stair-climber, workout-provenance]
category: architecture
date: 2026-12-13
severity: important
related_files: [DUNE/Data/Bluetooth/FitnessMachineService.swift, DUNE/Presentation/Exercise/CardioSession/FitnessMachineWatchWorkoutView.swift, DUNE/Presentation/Exercise/CardioWorkoutDetailSection.swift]
related_solutions: [docs/solutions/architecture/2026-12-12-gymkit-record-provenance.md, docs/solutions/healthkit/flights-climbed-tracking.md]
---

# Live fitness-machine floors and imported GymKit workout floors

## Problem

A Bluetooth climb counter, the last received value after a disconnect, and a floor count in a completed HealthKit workout have different lifetimes. Combining them under one measurement can carry floors into the next workout or display a locally entered correction over a subsequently verified Apple Health measurement.

## Solution

- Subscribe to the Step Climber or Stair Climber characteristic through a user-selected FTMS peripheral. Parse completed notification records and subtract the current workout baseline. A falling counter may rebase before the first progress. After progress, a reset freezes the last observation without adopting it as a fresh value.
- On disconnect, present the retained count as the last received value. On retry, cancel the old GATT connection and wait for the peripheral to become disconnected before reconnecting. The active workout timer and Watch heart rate have independent lifecycles.
- Identify Watch relay messages by the start timestamp already shared by workout mirroring and WatchConnectivity. Require that identity on both sides and reject out-of-order snapshots. Persist a phone-session floor count only if the final reading is current, recent, and from that session.
- Query confirmed GymKit workouts through the existing HealthKit service when the user checks again. For W28, prefer valid GymKit measurements even if a local record is linked. Store a console value separately when an imported workout lacks floors. Preserve the existing local workout edit behavior in W27.

## Prevention and verification

Use the FTMS parser and service fixtures for split records, pre-workout resets, and stale readings; test both linked and imported GymKit records for measurement precedence. The equipment UI runs use synthetic FTMS and HealthKit data. Actual packet behavior from a physical machine and real cross-device data delivery need their own verification.

Use an inline navigation title for the nested equipment picker. Mark the workout card as an accessibility container so that state labels and child actions retain their own identifiers.

[Implementation plan](../../plans/2026-12-13-gym-equipment-live.md) · [Native capture evidence](../../design/phone-design-map/actual/gym-equipment-live-2026-12-13/index.html)
