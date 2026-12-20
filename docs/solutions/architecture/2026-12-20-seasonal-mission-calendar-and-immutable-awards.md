---
tags: [seasonal-missions, recurring-calendar, healthkit, watch-connectivity, awards, backup]
date: 2026-12-20
category: architecture
status: implemented
severity: important
related_files:
  - DUNE/Domain/Models/SeasonalMission.swift
  - DUNE/Domain/UseCases/SeasonalMissionEvaluator.swift
  - DUNE/Presentation/Life/SeasonalMissionModel.swift
  - DUNE/Data/Persistence/SeasonalMissionStore.swift
  - DUNE/Resources/SeasonalMissions/SeasonalMissionCatalog.json
  - scripts/generate-seasonal-edition.py
---

# Solution: Recurring seasonal missions with immutable annual awards

## Problem

Date-bound workouts need to produce collectible badges per year. A single event ID, unversioned artwork or a mutable catalog would conflate historical awards. Gregorian, weekday, Korean lunar and organizer-announced dates cannot all be advanced by adding a fixed day count. Late-sync workouts and duplicate phone/Watch recordings can otherwise cause missed or repeated credit.

## Solution

- A stable event identifier and local Gregorian occurrence interval produce the `eventID:year` identity. A seven-day late-sync window allows evidence arriving after an event only when the underlying sample occurred inside the event.
- Fixed and weekday rules run locally every year. Korean lunar and announced dates enter the catalog after source confirmation. The monthly read-only catalog action checks the current and next years and uploads a source-backed candidate.
- The 2027 illustration assets and versioned annual composition recipe produce stable, edition-specific artwork. The earned display snapshot preserves definition and dates even if a later catalog removes that event. Keep issued assets and old renderer versions available.
- Eligible workouts are bounded, validated, deduplicated by explicit source identity and temporal evidence. Overlapping distance groups credit the largest record. Same-source IDs are authoritative, while proximity matching also requires the workout intervals to overlap so adjacent workouts remain distinct. HealthKit empty or unavailable readings cannot fabricate an award. Exercise evidence refreshes on relevant local saves, calendar changes, timezone changes and HealthKit observer signals.
- The receipt and interests share an atomic store envelope. Backup validates the envelope and merges receipts additively. Watch receives small summaries and matching artwork with a bounded payload and stale action state. A fresh currently actionable workout gets the first carousel card, ahead of expired events still in the late-sync allowance.

## Prevention

- Verify both current and future event windows and cross-year boundaries using explicit local calendar dates. Never generate Korean lunar dates from Foundation's Chinese calendar without verifying the Korean calendar.
- Keep the complete issued event and artwork version on every earned receipt. Preserve older asset names and recipe behavior when updating the catalog.
- Test source unavailability, an immediate new HealthKit sample, local-only data, adjacent sessions, overlap, late receipts, independent years, backup and UI transitions with synthetic records. A participatory window must fit the complete evidence lookback including the late-sync allowance, currently 38 + 7 calendar days.
- Update the observer registration test's exact count and frequency assertions when adding a HealthKit sample type. Reset the seasonal store in UI fixture setup to make interest and award checks independent.

## Lessons Learned

- Foundation `.chinese` in a Seoul timezone produced February 6 for the 2027 lunar New Year, while the KASI calendar reports February 7. Source confirmation is essential for these distinct calendars.
- The shared dashboard refresh coordinator deliberately throttles events. A seasonal evidence signal can refresh the mission without waiting for that unrelated refresh window.
- A catalog definition can change after issue. The receipt needs the immutable display snapshot in addition to its stable ID and recipe version.
- A full Watch swipe can skip multiple independent carousel pages. A directly actionable mission is placed first so the native card and workout action have a stable user entry point; the other workout cards keep their ordering.

## Release notice

대상은 다음 출시의 새 기능 공지 후보입니다. 사용자는 Today, Activity, Life의 기간 한정 미션에서 연도와 세계/국가별 컬렉션을 선택합니다. 기념일 기간에 지원되는 운동 또는 HealthKit 기록이 들어오면 해당 연도의 배지가 자동으로 획득됩니다. Watch에서는 동기화된 현재 미션과 운동 시작 경로를 확인할 수 있습니다. 대상 앱 버전 확정 후 실제 캡처와 함께 공지 카탈로그에 등록합니다.


## Verification

76 focused native unit tests and 10 maintenance tests passed. Four unique iPhone, iPad and each Duo posture UI tests passed, plus the Watch first-card and workout-selection UI test. [70 actual screen captures](../../design/phone-design-map/actual/seasonal-missions-2026-12-20/index.html) record their source revisions and device provenance. Watch pairing and physical HealthKit authorization were outside the simulator verification.
