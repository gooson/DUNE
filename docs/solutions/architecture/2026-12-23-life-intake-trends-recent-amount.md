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

## L01 follow-up

The user approved a correction to the pinned-habit placement. The existing `LifeJournalPins` UUID selection now renders every eligible pinned habit as a normal record row immediately below the date. The duration-only card and its separate replay input were removed. Existing recorded habit values and pin IDs keep their original storage. The earlier duration UI evidence below describes the initial revision. The [follow-up actual gallery](../../design/phone-design-map/actual/life-habit-pins-2026-12-23/index.html) records nine passing native UI cases and 25 captures. The count regression test now confirms that unchanged Save is disabled, adds an amount, reopens the saved total, and confirms the pin after relaunch.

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

The user revised the merge condition to supported simulator checks. The dedicated iPhone and 46mm Watch simulators were actually paired and reported active and connected on iOS/watchOS 27.3. A production phone launch was initially gated by iCloud onboarding; after applying the simulator-only onboarding preference, the phone logged WCSession initialization and activation request, then “WCSession has not been activated”. The Watch logged paired, reachable and companion-app-installed. The synthetic phone history (347 mL water and 83 mg caffeine with 271 mL included water) never arrived in the Watch's production state file in the bounded observation. Rebooting both owned instances and launching the phone first did not produce the matching snapshot. Consequently actual receipt and background transfer remain unverified. Existing domain codecs, queue/receipt and native device-local read-back are verified independently.

- Standard generic iOS build: passed, including Watch app compilation. String catalog manual and format checks passed after build.
- Isolated macOS Swift Testing package with the exact intake ledger, intake transport DTO declarations and `IntakeLedgerTests.swift`: 22 tests passed, including three calendar ranges, legacy payload and long recording gap, receipt order/undo and inclusion.
- Standard iPhone 18 Pro iOS 27.3 test runner: all 22 intake tests passed. Nineteen distinct intake UI cases passed across the scoped run and failure-specific repairs. The final chart uses directional pan/tap and visible bars; direct tap, scrub, vertical scroll, range selection, and chart add/back passed on the final chart source. After integrating the main branch with the meal card, the balanced-card and chart-gesture selectors also passed on the integrated iPhone build.
- Watch Series 12 46mm and Watch SE 3 40mm: seven distinct intake UI cases per size passed. The 40mm initial run exposed label truncation and overshooting scroll gestures. The native repeat action was separated from the serving name, and the test scans now use short settled scroll steps. All five recent-record cases passed on 40mm, and four affected recent-record cases passed again on 46mm at 55cf1c9e4. Both sizes confirmed water, coffee with included volume, queue durability and undo after relaunch, presets, options and favorites.
- iPad Pro 13-inch, Duo folded and Duo unfolded: three affected native UI selectors passed on each configuration (balanced cards/duration, water trend and caffeine trend). Duo verified active LCD 1398×2034 and LCD-1 2007×2853 before and after execution. Folded XCTest PNGs are 1398×2034, unfolded 2006×2852 (one-pixel viewport rounding).
- Total: 22 standard unit tests and 42 unique device-specific UI cases passed; 52 new actual PNGs with test/source provenance are linked in the [actual design map](../../design/phone-design-map/actual/life-intake-trends-2026-12-23/index.html) and its [verification record](../../design/phone-design-map/actual/life-intake-trends-2026-12-23/verification.json). The simulator pairing/transport limitation is recorded above.
- Announcement candidate: ‘수분·카페인 추이와 최근량 다시 기록’. Entry: Life → 빠른 기록 → 수분·카페인, or Watch home → 섭취 기록. Use verified native screenshots and publish after version assignment.
