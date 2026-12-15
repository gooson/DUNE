---
tags: [readiness, activity, swiftui, healthkit, testing]
date: 2026-12-16
category: architecture
status: implemented
severity: important
related_files: [DUNE/Domain/UseCases/CalculateTrainingReadinessUseCase.swift, DUNE/Presentation/Activity/TrainingReadiness/TrainingReadinessDetailView.swift]
related_solutions: [2026-11-03-readiness-detail-factor-and-trend-layout.md, 2026-12-16-body-age-estimate-evidence.md]
---

# 운동 준비도 점수에 사용한 기록을 같은 계산에서 설명하기

## 문제

Activity는 현재 준비도에 사용한 기록 날짜를 보여준다. A02에서 요인의 점수와 가중치를 읽어도 당시 어떤 값과 개인 기준을 비교했는지 확인하기 어려웠다. 현재 건강 기록을 다시 읽으면 새 값이 섞일 수 있어서 계산과 근거의 날짜·집계 기준을 함께 보존해야 한다.

## 구현

- 계산기가 검증한 HRV 일평균, 개인 기준값과 기록일 수, 최근 안정 시 심박수, 수면 요약, 마지막 운동일과 HRV 추세의 관측값을 준비도 결과로 반환한다. 기존 점수 식과 발행 조건을 적용한다.
- A02는 현재 점수의 구성 행에서 근거 시트를 연다. 당일 안정 시 심박수 조회가 반환한 값은 날짜 단위로 표시한다. 실제 표본 시각을 보존한 최근값에 한해 시각도 표시한다.
- HRV·안정 시 심박수·수면은 기존 지표 기록 목록을 연다. 준비도에 사용한 날짜나 기간을 목록 상단에서 확인할 수 있다. 근육 지도는 같은 평가에 사용한 부위별 피로 상태를 읽는다.
- 날짜·값·구성 비중의 확인은 현재 준비도 결과에 묶는다. 점수가 다시 계산되면 열려 있던 근거 시트를 닫는다.

| 변경 지점 | 담당 동작 |
| --- | --- |
| `CalculateTrainingReadinessUseCase.evaluate` | 검증한 입력과 기준을 `TrainingReadiness.factorEvidence`로 반환 |
| `ActivityViewModel` | 평가 당시의 피로 상태와 안정 시 심박수의 시각 정밀도 전달 |
| `TrainingReadinessDetailView`와 `AllDataView` | 요인 시트와 기록 목록에 반영 날짜·기간 표시 |

## Lessons Learned

같은 날짜라도 최신 표본, 하루 평균, 수면 요약 날짜는 서로 다른 관측이다. 화면에는 계산에서 사용한 집계 단위와 실제 정밀도를 함께 표시한다. 차트 기간과 현재 점수의 근거 범위는 독립적으로 유지한다.

## 검증과 공지

합성 시드에서 Activity → 운동 준비도 → 점수 구성 → 기록으로 이동한다. 다섯 요인의 날짜·측정값, 지표 기록에서의 날짜·기간, 근육 지도와 뒤로 이동을 확인한다. iPhone·iPad·Duo 외부 화면과 내부 화면에서 A02와 다섯 시트를 각각 검증했다. 수면 단계의 정수 퍼센트 표시도 네 화면에서 별도로 검증했다. A02에 붙인 새 캡처에는 앱 소스 커밋, 기기, 화면, 실행 출처를 기록했다. [A02 실제 앱 화면](../../design/phone-design-map/actual/activity-readiness-factor-evidence-2026-12-16/index.html)

기능 공지 후보에 해당한다. 제목은 ‘운동 준비도에 사용한 기록 보기’다. 준비도 상세에서 관심 있는 요인을 누르면 점수에 사용한 값과 날짜를 볼 수 있다. 캡션은 ‘운동 준비도에서 요인을 선택하세요’와 ‘기록을 확인하고 지표 목록으로 이동하세요’를 사용한다. 공지 대상 출시 버전은 미정이다.
