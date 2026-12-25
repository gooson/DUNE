---
tags: [healthkit, activity-summary, badges, calendar, swiftui, history]
category: architecture
date: 2026-12-26
severity: important
related_files:
  - DUNE/Data/HealthKit/ActivityRingQuery.swift
  - DUNE/Domain/Models/ActivityRingHistory.swift
  - DUNE/Presentation/Life/BadgeUniverseModel.swift
  - DUNE/Presentation/Activity/ActivityRingRecordsView.swift
  - DUNE/Data/Persistence/BadgeUniverseStore.swift
related_solutions:
  - 2026-12-22-badge-universe-record-recovery.md
---

# 일별 활동 링과 배지의 최초 달성일 복원

## Problem

현재 목표를 과거에도 적용하면 달성일이 바뀐다. 운동 기록만으로는 일어서기와 미수신 기록을 판정할 수 없다. 누적 7일과 연속 7일을 함께 계산해도 두 배지가 서로 다른 날에 열릴 수 있다. 자정에 서머타임이 바뀌는 날에는 연속한 두 날짜의 시작 시각도 다르다.

## Solution

- HealthKit의 읽기 권한에 활동 요약을 추가한다. 요약 안의 움직이기 단위와 목표, 운동 시간, 일어서기 시간을 날짜별로 읽는다. 유효한 목표가 없는 항목은 비워 두고 정지한 날, 서로 상충하는 기록과 미래 날짜는 획득에서 제외한다.
- `ActivityRingHistory`가 현지 날짜를 키로 저장한다. 하루 전 날짜와 이전 달성일이 같은 날인지 비교한다. 누적 1·7·20·30·50일과 연속 7일을 각자 평가하고 최초 기준 통과일과 최고값만 도감에 보낸다.
- `BadgeUniverseStore`의 보호된 원자적 저장을 사용한다. 활동 링만 갱신할 때 다른 시리즈의 최고 기록을 보존한다. 이미 획득한 배지는 기록이 없더라도 유지하고 더 이른 증거를 찾으면 날짜를 보정한다.
- 오늘·주간·월간에서 같은 데이터를 읽는다. 배지의 획득일 버튼은 해당 날짜를 선택한 달력을 연다. 미획득 배지의 버튼은 오늘 날짜를 연다. 최신 조회에 실패하면 재시도 버튼을 표시한다.
- 승인된 12개 테마 원화와 메달 6개를 에셋으로 등록했다. 실제 달성률에 따라 SwiftUI가 미달성 구간과 목표 초과분, 진행 위치를 그린다.

## Prevention

새 목표를 추가할 때 도감 기준과 최초 획득일을 함께 검증한다. 빈 기록과 0을 구분한다. 날짜를 비교할 때 달력과 시간대를 명시하고, 달력 시작 시각이 바뀌는 지역을 포함한다. UI 테스트는 버튼의 접근성 식별자와 실제 레이블, 이동한 날짜를 함께 확인한다.

## Lessons Learned

테스트에서 버튼 이름을 일반 텍스트로 찾으면 화면에 있는 버튼도 누락된다. 작은 화면에서는 아래쪽 배지를 확인하기 전에 해당 줄을 스크롤해 보여야 한다. 획득일 버튼을 메달 바로 아래에 배치하고, 필터를 복원한 뒤 두 번째 줄의 배지까지 스크롤해 확인했다.

## Verification

일반 iOS 빌드와 선택한 단위 테스트 40개를 통과했다. 전용 iPhone 18 Pro Max에서 14개 경로, iPad Pro 13형과 Duo 접힘·펼침에서 각 2개 경로를 확인했다. 최종 변경의 영향 범위는 iPhone 4개, iPad와 Duo 두 자세에서 각 1개 경로로 다시 검사했다. [합성 기록을 사용한 실제 화면 45장](../../design/phone-design-map/actual/activity-rings-2026-12-26/index.html)과 [출처](../../design/phone-design-map/actual/activity-rings-2026-12-26/capture-index.json)를 보존했다. Duo는 활성 LCD와 실제 화면 크기로 구분했다. 실제 계정의 HealthKit 동기화와 힌지 각도 수치는 확인하지 않았다.
