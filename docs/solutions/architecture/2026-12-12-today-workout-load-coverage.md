---
tags: [activity, training-load, healthkit, workout-deduplication, calendar, data-coverage]
category: architecture
date: 2026-12-12
severity: important
related_files:
  - DUNE/Domain/Services/DailyWorkoutLoadService.swift
  - DUNE/Data/HealthKit/WorkoutQueryService.swift
  - DUNE/Presentation/Activity/ActivityViewModel.swift
  - DUNE/Presentation/Activity/DailyWorkoutLoadView.swift
related_solutions:
  - 2026-11-03-training-volume-calendar-window-source-alignment.md
---

# 오늘 운동량과 개인 범위의 기록 범위

## 문제

기존 훈련부하 차트에는 날짜별 점수와 소스가 있다. 오늘 운동 합계는 운동별로 추적할 수 있고, HealthKit 조회 실패나 운동 강도 미수신과 확인된 운동 0건을 구별해야 한다. 차트의 빈 날짜 버킷과 0점은 이 구분을 보존하기 어렵다.

## 해결

| 파일 | 변경 |
|---|---|
| DailyWorkoutLoadService.swift | 완료 운동을 지역 달력의 시작일에 귀속하고 누적, 이전 28일 기준선, 회복 근거, 각 운동 기여를 같은 단위로 계산한다. |
| WorkoutQueryService.swift · EffortScoreService.swift | Activity의 범위 조회에 저장된 심박 구간과 원본 기록 출처를 포함한다. 심박 데이터가 부족한 운동에서만 저장된 사용자 강도 또는 추정 강도를 조회하며 동시 조회를 네 건으로 제한한다. |
| ActivityViewModel.swift | 기존 Activity 기간 조회를 공유하고 정확한 HealthKit 링크·아카이브 식별자·기존 DUNE 근접 매칭을 활용한다. 조회 시각과 시간대가 바뀐 뒤의 합계를 미확인으로 처리한다. |
| DailyWorkoutLoadView.swift | 누적과 권장 띠를 같은 축에 표시한다. 같은 Activity 내비게이션에서 권장 범위 근거와 운동별 기여로 이동한다. |

점수는 활성 운동 시간에 0–1 강도 가중치를 곱한다. 저장 심박 구간이 활성 시간의 80% 이상을 포괄하면 구간별 가중치를 사용한다. 그다음 평균 심박의 DUNE 구간과 저장된 운동 강도를 적용한다. 강도나 시간을 확인할 수 없는 경우 운동 행에 사유를 표시하고 합계에서 제외한다.

오늘 이전 28일 중 계산 가능한 운동일이 일곱 날 이상이고 오늘의 측정 기반 준비도와 수면이 있으면 범위를 계산한다. 기존 준비도에 반영된 수면을 설명에 표시한다. 이전 운동일의 중앙값과 상위 사분위수에 준비도 계수 `0.5 + score / 200`을 곱한다. Apple 건강 가시성이 확인되지 않은 경우에는 확인한 기록의 범위를 화면에 표시한다.

## 재발 방지

- 조회의 기준 시각과 시간대, 운동의 귀속 날짜, 기준선 기간을 함께 검증한다. 자정을 넘겨 시작한 조회 결과를 새 날짜의 관측으로 사용하면 0건이 잘못 표시될 수 있다.
- 한 운동에 여러 저장 출처가 있으면 정확한 연결 식별자를 먼저 사용한다. 이름과 시간의 근접성은 DUNE에서 쓴 운동의 이전 형식에만 적용한다.
- 두 건강 저장소의 빈 응답은 독립된 가시성 상태로 취급한다. 스냅샷 근거가 없거나 실패한 경우 표본 부족 진행률을 근거 화면에 표시하지 않는다. [Apple HealthKit 읽기 권한](https://developer.apple.com/documentation/healthkit/authorizing-access-to-health-data)

## 검증 기록

- 초기 기준 `db3852579`, 단위 검증 통합 기준 `0b66cc46c`, PR 통합 기준 `99ce32ead`. 계산과 Activity 연동 단위 테스트 34개가 초기 검증 소스 `7bebc8ca4`와 통합 소스 `0507b2622`에서 각각 통과했다. 이후 main의 붉은 숨결 테마를 통합한 소스에서는 Swift 구문 검사와 디자인맵 검사를 했다.
- iPhone 17 전용 시뮬레이터의 `DUNEUITests/DailyWorkoutLoadUITests` 표준 실행은 최초와 조건부 재시도 모두 저장소 잠금 대기 60초에서 끝났다. XCTest가 시작되지 않았다. 일반 iPhone, iPad, Duo 접힘·펼침에서 A01·A22·A23의 새 캡처는 대기 상태다.
- [레이아웃 및 조작 시안](../../design/layout-map/today-workout-load.md)에서 합성 기록 상태와 이동을 확인할 수 있다. [초안 PR #1138](https://github.com/gooson/DUNE/pull/1138)

## 리뷰 후속 검증

- `306957a57`에서 오늘 운동 부하용 보완 강도를 기존 훈련 부하의 강도 필드와 분리했다. `ActivityViewModelTests`와 `DailyWorkoutLoadServiceTests`의 단위 테스트 35개가 통과했다. 새 회귀 테스트는 보완 강도만 있는 과거 운동이 기존 훈련 부하를 바꾸지 않는지 확인한다.
- 전용 iPad Pro 13-inch에서 `DailyWorkoutLoadUITests/testReadySummaryEvidenceAndContributions`의 첫 실행은 테스트 코드의 actor 격리 오류로 컴파일 단계에서 멈췄다. `7dd4e51ca`로 수정한 뒤 `DUNEUITests`의 `build-for-testing`은 성공했다. 표준 실행 재시도는 저장소 공용 잠금 대기 60초에서 끝나 XCTest가 시작되지 않았다.
- Duo 실행도 공용 잠금 확인 단계에서 보류했다. 일반 iPhone, iPad, Duo 접힘·펼침의 A01·A22·A23 실제 캡처는 대기 상태다. PR은 초안으로 유지했다.

## 최종 실제 UI 검증

- 앱·UI 테스트 소스 `2387492df`에서 공용 잠금을 획득한 뒤 기기별 표준 실행을 완료했다. 일반 iPhone 7개, iPad 1개, Duo 접힘 1개, Duo 펼침 1개가 통과했다. 전용 일반 iPhone에서 최대 글씨의 권장 범위·운동별 기여, 기준선 부족, 강도 누락, 0건, 부분 합계, 조회 실패를 확인했다.
- 네 기기 구성에서 요약 42점, 권장 범위 40.6–42.8점, 범위 내 상태, 걷기 18점과 계단 24점, Activity로 돌아가는 경로를 확인했다. Duo는 활성 패널을 실행 전후 읽고 해당 패널에서 직접 캡처했다. [실제 화면 19장과 출처](../../design/phone-design-map/actual/today-workout-load-2026-12-12/index.html)

## 확인한 설계 원칙

운동 기여의 강도가 비어 있다는 사실과 운동 기록의 읽기 범위가 불명확하다는 사실은 별개다. 합계 상태와 범위 근거에 각각 남겨야 사용자가 수치의 범위를 읽을 수 있다.
