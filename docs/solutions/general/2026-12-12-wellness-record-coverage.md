---
tags: [healthkit, wellness, record-coverage, provenance]
category: general
date: 2026-12-12
severity: important
related_files:
  - DUNE/Domain/Models/WellnessRecordCoverage.swift
  - DUNE/Data/HealthKit/WellnessRecordCoverageLoader.swift
  - DUNE/Presentation/Wellness/WellnessRecordCoverageView.swift
related_solutions:
  - docs/solutions/healthkit/2026-12-05-wellness-sleep-source-intervals.md
---

# HealthKit의 기록 일수와 추정 결과를 구분한다

## Problem

수면과 활동 기록의 최근 범위를 사용자에게 보여줘야 했다. HealthKit 조회 어댑터 일부는 기능 미지원 시 빈 목록을 반환해, 이 결과를 바로 표시하면 실제로 기록을 조회한 뒤 비어 있는 경우와 구분할 수 없었다. 또 기기명이 있을 때 기록 앱을 버리면 어떤 앱에서 데이터를 기록했는지 알 수 없었다.

## Solution

| 파일 | 변경 | 이유 |
|---|---|---|
| `WellnessRecordCoverage.swift` | 달력 기준 완료된 28일을 만들고 날짜별 최신 측정을 선택 | 중복 표본과 당일 부분 집계가 기록 일수를 부풀리는 것을 막는다. |
| `WellnessRecordCoverageLoader.swift` | 지표별로 기존 조회 서비스를 실행하고, 미지원이나 실패를 별도 상태로 전달 | 다른 지표가 실패해도 성공한 데이터를 볼 수 있다. |
| `VitalsQueryService.swift` | VO₂ max 범위 조회에 기록 앱과 기기 정보를 포함 | 개별 측정에서 확인 가능한 출처를 보존한다. |
| `WellnessRecordCoverageView.swift` | 기록 분포, 기간, 지표 상세와 재시도 표시 | 사용자가 공백과 조회 실패를 구분할 수 있다. |

범위는 현지 달력에서 `start <= date && date < end`로 판정하며 `end`는 오늘 시작 시각이다. 수면은 기존 wake-day 분류와 채택 구간을 재사용한다. 걸음 수는 Apple 건강 일별 집계 경로를 표시한다. 수면·안정시 심박수·VO₂ max는 확인 가능한 기록 앱과 기기명을 표시한다.

## Prevention

- HealthKit 기능 사용 가능 여부와 실제 데이터 조회 결과를 구분한다. 빈 결과만으로 읽기 권한이 거부됐다고 판단할 수 없다.
- 일별 집계를 위한 날짜 범위 계산에 고정 초 단위를 사용하지 않는다. 자정과 DST를 단위 테스트에 포함한다.
- 각 기기에서 눈에 보이는 앱 언어와 테스트 프로세스의 언어를 구분한다. 고정 영어 fixture의 날짜는 기대값도 `en_US`로 포맷한다.

## Lessons Learned

관측일 수는 기록이 있는 범위를 설명한다. 나이 수치는 모형의 입력 호환성, 배포 권한, 반복 측정 타당성을 따로 검증한 후 다룬다. 레이아웃은 기록 수집과 나이 산출을 독립적으로 발전시킬 수 있다.

기록 시각, 채택 출처, 부재와 조회 실패를 합성 데이터로 검증했다. 단위 3건과 iPhone·iPad·Duo 접힘·펼침 UI 8건이 통과했다. 새 화면의 [실제 캡처와 출처](../../design/phone-design-map/actual/wellness-record-coverage-2026-12-12/index.html)를 등록했다.
