---
tags: [wellness, healthkit, record-coverage, provenance, calendar]
category: architecture
date: 2026-12-16
status: implemented
severity: important
related_files:
  - DUNE/Data/HealthKit/WellnessRecordCoverageLoader.swift
  - DUNE/Domain/Models/WellnessRecordCoverage.swift
  - DUNE/Presentation/Wellness/WellnessRecordCoverageView.swift
related_solutions:
  - docs/solutions/architecture/2026-12-16-body-age-estimate-evidence.md
  - docs/solutions/healthkit/2026-12-05-wellness-sleep-source-intervals.md
---

# 웰니스의 날짜별 기록과 출처 연결

## Problem

28일 기록을 보려면 웰니스에서 신체 나이 카드를 먼저 열어야 했다. 조회 결과가 빈 날과 조회할 수 없는 날도 같은 빈 칸으로 보였다. 측정 시각을 날짜 키로 사용하면 자정이 아닌 VO₂ max 기록의 출처 화면에서 같은 값을 찾지 못할 수 있다.

## Solution

| 위치 | 변경 |
| --- | --- |
| H01 Wellness | 측정 기록에서 28일 기록 범위를 직접 연다. 신체 나이 카드는 추정 나이와 만 나이를 요약하고 계산 상세로 연결한다. |
| `WellnessRecordCoverageLoader` | 유형별 이력 경계를 한 번 조회한 뒤 완료된 기간의 지표를 읽는다. 경계 조회가 실패하면 화면에서 다시 시도할 수 있다. |
| `WellnessRecordCoverage` | `Reading.day`를 현지 달력의 날짜로 정규화하고 `measuredAt`에 원본 시각을 유지한다. 잘린 수면과 걸음 합계는 보류한다. 경계 이후 점 측정은 해당 날짜에 표시한다. |
| H15·H16 | 선택일 상태, 측정값과 출처에 같은 스냅샷을 사용한다. 수면과 안정 시 심박수는 채택된 기록과 겹친 기록을 표시한다. 걸음에는 Apple 건강 일별 합계라는 집계 출처를 표시한다. |

## Prevention

경계 이후에 보이는 첫 수면 조각이 이전 밤의 일부일 수 있으므로 기상일 조회 창도 확인한다. 날짜 선택 테스트는 자정이 아닌 샘플로 실행하고, 출처까지 선택일의 값이 이어지는지 확인한다. 기록 없음, 이력 범위 밖, 하루 중 일부만 조회 가능, 실패를 각각 검사한다.

## Lessons Learned

기상일과 측정 시각은 목적이 다르다. 날짜 키를 읽기 결과에서 한 번 정규화하면 달력, 기록 목록, 출처가 같은 값을 참조할 수 있다. 출처가 제공하는 측정·수신 시각과 앱의 조회 시각은 별도 필드로 유지한다.

## 확인과 공지 자료

공지 후보는 ‘웰니스 28일 기록’이다. Wellness → 측정 기록 → 28일 기록 범위에서 지표와 날짜를 고르면 측정값과 출처로 이어진다. iPhone·iPad·Duo에서 합성 기록으로 검증한 화면을 공지 원본으로 사용한다. 실제 배포 버전은 릴리스에서 결정한다. [전후 화면과 테스트 출처](../../design/phone-design-map/actual/wellness-coverage-provenance-2026-12-16/index.html)
