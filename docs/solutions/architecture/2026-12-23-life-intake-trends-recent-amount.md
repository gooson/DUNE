---
tags: [life, intake, hydration, caffeine, watchconnectivity, calendar, persistence, swiftui]
category: architecture
date: 2026-12-23
severity: important
related_files:
  - DUNE/Domain/Models/IntakeLedger.swift
  - DUNE/Domain/Models/WatchConnectivityModels.swift
  - DUNE/Data/Persistence/IntakeStore.swift
  - DUNE/Presentation/Life/LifeIntakeSection.swift
  - DUNE/Presentation/Life/LifeIntakeTrendView.swift
  - DUNEWatch/Views/WatchIntakeView.swift
---

# Preserve confirmed intake amounts across calendar gaps and devices

## Problem

Life previously had selected-day totals and a list but limited visibility of day-to-day water and caffeine trends. The Watch snapshot retained only today and yesterday. A recommendation based on that window lost the last serving after a recording gap. A caffeine entry can also include a beverage volume in hydration, which must remain part of the same entry when the user repeats it.

## Solution

- `IntakeLedger.dailyHistory` groups stored entries by calendar day in a single pass, applies goal changes on their effective dates, and returns every date in the requested range. The per-day `IntakeSummary` remains the source for included hydration and caffeine totals. Missing values remain optional.
- `IntakeRecord.mostRecent` selects the latest included entry by kind, with record ID as deterministic tie-break. A coffee's water contribution cannot replace a plain water recommendation.
- `IntakeSnapshot.recentRecords` carries at most one older confirmed entry per kind separately from the current two-day totals window. The optional field supports older senders and receivers. The Watch masks records with pending create/delete identifiers until the corresponding receipt is applied. Revision and generated-at ordering keep old snapshots from reversing newer state.
- Today uses the existing fresh record/save and undo paths to repeat water or caffeine. On a past date the form confirms the quantity and time first. A duration habit remembers only a successfully saved explicit addition. The existing daily total editor still owns validation and persistence.
- `--ui-test-intake-recent` seeds synthetic examples only inside `--ui-test-intake`. An optional validated UUID under `IntakeUITests/` provides isolated on-disk relaunch testing; both fixture modes disable intake transport. This avoids merging fictional test entries with real data.

## Prevention and lessons

Keep transport-window totals and recommendation history separate. A range chart must preserve missing dates and historical goals, and a drink must retain its caffeine and water fields together. When testing a real persisted repeat, assert the original record IDs and values after relaunch, then verify the undo result after another read. A synthetic snapshot and a local queue prove device-local behavior only. Physical paired devices are required to verify Apple's background `transferUserInfo` transport, receipt, and undo. [Apple WCSession documentation](https://developer.apple.com/documentation/watchconnectivity/wcsession/transferuserinfo%28_%3A%29)

## Verification and release announcement

- Standard generic iOS build: passed, including Watch app compilation. String catalog manual and format checks passed after build.
- Isolated macOS Swift Testing package with the exact intake ledger, intake transport DTO declarations and `IntakeLedgerTests.swift`: 22 tests passed, including three calendar ranges, legacy payload and long recording gap, receipt order/undo and inclusion.
- Repository iOS test runner: two attempts stopped before test start at the simulator lock (60s and 600s). iPhone/iPad/Duo and Watch native UI execution and new actual screenshots remain pending. The approved HTML is a synthetic design only.
- Physical device discovery found a physical iPhone and iPad but no Apple Watch. Actual paired transport, receiving device read-back and reconnect/undo remain pending. The draft PR stays open until this evidence is available.
- Announcement candidate: ‘수분·카페인 추이와 최근량 다시 기록’. Entry: Life → 빠른 기록 → 수분·카페인, or Watch home → 섭취 기록. Use verified native screenshots and publish after device validation and version assignment.
