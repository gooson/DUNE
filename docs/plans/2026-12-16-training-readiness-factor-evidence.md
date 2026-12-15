---
topic: 운동 준비도 요인별 근거
date: 2026-12-16
status: implemented
confidence: high
related_solutions:
  - ../solutions/architecture/2026-11-03-readiness-detail-factor-and-trend-layout.md
  - ../solutions/architecture/2026-12-16-body-age-estimate-evidence.md
---

# 운동 준비도 요인별 근거 구현 계획

## 목표

[승인한 A01·A02 시안](../design/layout-map/training-readiness-evidence-proposal.html)을 Activity의 실제 화면에 적용한다. A02의 기존 계산 날짜 자리와 다섯 요인 행, 근거 시트에 집중한다. 기존 점수 발행 조건, 가중치와 차트 동작을 기준으로 검증한다.

## 영향 파일 및 구현 단계

| 단계 | 파일 | 작업 |
| --- | --- | --- |
| 1 | `TrainingReadiness.swift`, `CalculateTrainingReadinessUseCase.swift`, `ActivityViewModel.swift` | 같은 계산에서 검증한 입력과 계산 기준을 점수에 함께 반환한다. RHR 조회 분기에 따라 실제 표본 시각 유무를 보존한다. |
| 2 | `TrainingReadinessDetailView.swift`, Activity 경로, 기존 지표 목록, Shared 문자열 카탈로그 | 요인 행의 기존 위계와 색을 사용해 시트를 연다. 기존 기록 목록과 근육 지도에 연결한다. 집계가 다른 목록에는 원래 날짜나 기간을 근거 화면에 표시한다. |
| 3 | `CalculateTrainingReadinessUseCaseTests.swift`, `TrainingReadinessDetailRedesignTests.swift`, 실제 디자인맵 | 수치와 입력 정합성, 다섯 요인의 화면 및 기록 진입, 날짜·표본 시각 경계를 확인한다. |

계산 후 근거를 다시 조회하면 다른 데이터가 사용될 수 있다. 기존 계산기의 필터와 기준 집계를 재사용하고, 근거는 앱 메모리에 둔다. 상세 차트는 기존 조회 흐름을 사용한다. RHR의 당일 값에는 날짜만 표시하고 실제 표본 시각을 보존한 fallback만 시각을 함께 표시한다. 이력 제한은 실제로 확인할 수 있는 경우에만 명시한다. 누락, 기준일 미달, 실패에는 기존 A01의 점수 및 상태 계약을 적용한다.

## 검증

- `CalculateTrainingReadinessUseCaseTests`에서 요구 기록일, 최근 값, 가중치, 결측 동작과 근거 일치 여부를 확인한다.
- `TrainingReadinessDetailRedesignTests`의 관련 selector에서 Activity 진입, 계산 시각, 5개 요인, 시트 닫기, 기록 목록과 근육 지도 경로를 검증한다. 전용 시뮬레이터에서 화면을 수집해 변경된 A02와 시트의 실제 디자인맵을 갱신한다.
- 문자열 포매터와 수동 추출 플래그를 빌드 전후 확인한다. CI 정책은 기존 실행 범위를 사용한다.

## 리스크와 경계

기존 점수에는 근거가 없을 수 있다. 출처·행동 버튼은 보존된 입력과 재사용 가능한 진입점이 있을 때 제공한다. 기간과 데이터 공백을 구별하고, 근육 피로와 추세에 센서 원본이나 단일 운동을 추정하지 않는다. 지원 언어와 좁은 폭에서 날짜·가중치·수치를 읽을 수 있는지 확인한다.
