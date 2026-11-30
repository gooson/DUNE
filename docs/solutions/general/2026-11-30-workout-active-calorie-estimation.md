---
tags: [calories, met, healthkit, workouts, watchos, rest-timer, draft-recovery]
date: 2026-11-30
category: general
status: implemented
severity: important
related_files:
  - DUNE/Domain/UseCases/CalorieEstimationService.swift
  - DUNE/Presentation/Exercise/CardioSession/CardioSessionViewModel.swift
  - DUNE/Presentation/Exercise/WorkoutSessionViewModel.swift
  - DUNE/Presentation/Exercise/CompoundWorkoutViewModel.swift
  - DUNEWatch/Views/SessionSummaryView.swift
related_solutions:
  - docs/solutions/healthkit/2026-03-30-watch-strength-calorie-estimation.md
---

# 운동 활동 kcal과 세션 시간의 일치

## Problem

기본 MET 계산에 안정 시 소모가 포함된 채 HealthKit의 활동 에너지로 내보내졌다. 유산소는 체중 70kg이 고정이었고, 서로 다른 장비에 같은 저항 레벨 배율을 적용했다. 복합운동에서는 각 종목 모델의 시작이 같아 운동 시간이 중복됐고, Watch는 세션의 센서 kcal을 완료 종목 수로 나눴다. [133개 기본 운동과 공개 기준 비교](../../reviews/2026-11-30-workout-calorie-audit.md)

## Solution

| 경로 | 적용한 규칙 |
|---|---|
| 기본 MET | `max(MET - 1, 0) × 체중 × 활동시간(시간)`. 음수 또는 비유한 휴식을 거부한다. HealthKit에서 이미 들어온 활동 에너지는 그대로 쓴다. |
| iPhone 유산소 | 운동 설정 체중을 사용한다. 트레드밀에서 HealthKit 체중을 읽으면 경사 및 MET 경로에 같은 체중을 사용한다. 거리와 경사를 확보하면 ACSM 순 활동량을 먼저 적용한다. 야외 걷기·달리기에는 유효한 GPS 페이스 구간을 적용한다. 계단·일립티컬은 장비 레벨을 기록하고 기본 MET으로 추정한다. |
| iPhone 근력·복합운동 | 현재 선택한 종목의 경과를 누적하고 종목 사이 대기를 제외한다. 세트 사이 휴식 타이머는 실제 경과를 칼로리에 반영하고 기존 예정 휴식 설정을 보존한다. 현재 템플릿 경로는 종목마다 공통 세션을 새로 열며, 실시간 운동은 사용자가 입력한 세트 시간을 실제 세션 구간 안에서만 칼로리에 반영한다. 단독 소급 입력은 사용자 입력 시간을 반영해 저장 종료 시각에서 소급한다. |
| 복합운동 초안 | 현재 형식에는 종목별 누적 시간을 저장한다. 이전 초안은 저장 시점까지의 경과를 완료 세트 수로 배분한다. 실제 구간을 복구할 수 없는 이전 형식의 근사이며 앱 종료 뒤 시간은 더하지 않는다. HealthKit에 저장하는 종목 구간은 연속으로 배치해 겹침을 방지한다. |
| Watch 근력 | 센서 활동 kcal의 세션 합계를 보존하며 종목별 경과시간 비중으로 배분한다. 다음 종목의 시계는 Start에서 시작한다. 센서값이 없으면 설정에서 동기화한 체중으로 MET 활동 kcal을 추정한다. 이전 복구 데이터에 종목 시간이 없으면 균등 배분을 유지한다. |
| Watch 트레드밀 | 기존 경사 기반 활동량을 요약과 로컬 기록에 표시한다. Watch가 측정한 활동 에너지는 원래 값으로 보존한다. HealthKit 체중이 없을 때에는 iPhone에서 동기화한 운동 체중을 사용한다. |
| 기존 운동 기록 | 이미 확정된 kcal은 재계산하지 않는다. 기존 식별자 및 SwiftData/HealthKit 동기화 구조를 유지한다. |

## Prevention

- 제품 간 비교에서 활동·총량의 정의, 체중, 지속시간, 유휴·정지 구간을 맞춘다. HealthKit 활동 에너지를 받았으면 1 MET를 다시 빼지 않는다.
- 선택된 종목 시계와 내보낼 종목 기록의 구간 합계가 운동 시간을 초과하지 않는지 검증한다. 초안은 clock 키 유무를 모두 테스트한다.
- 장비 수준을 실제 와트나 계단/분과 직접 연결하기 전에 기기 모델별 대응을 측정한다. 실내 자전거·로잉 파워, 수영 영법, 등산 경사와 하중 같은 후속 개선 조건은 감사 문서의 운동별 비교를 따른다.

## Lessons Learned

같은 70kg·30분·3.5 MET 입력으로 기준 `fc0f9d109`의 서비스는 122.5 kcal, 변경본은 87.5 kcal을 반환했다. 이는 측정 기준을 맞춘 산식 검증이다. 장비를 붙인 실측, 개인 운동기록 비교, HealthKit 실기기 쓰기·재수입 정확도는 추가 증거가 필요하다. [구현 계획](../../plans/2026-11-30-workout-active-calories.md)

## Verification

- 네이티브 단위 검증은 실제 휴식·근력 기록·복합 세션 103개와 칼로리·유산소·트레드밀 54개를 통과했다. 경사 10%, 1km, 80kg 실내 달리기 fixture에서 저장할 추정값은 116 kcal였다.
- 일반 iPhone, iPad, Duo 접힘, Duo 펼침에서 각각 근력 휴식과 복합 운동 전환 테스트를 통과했다. Duo는 활성 외부·내부 패널을 실행 전후 조회하고 체크포인트에서 실제 PNG와 접근성 트리를 확보했다. 각 맵에 화면별 출처를 기록했다. [실제 화면 디자인맵](../../design/phone-design-map/actual/index.html)
- Watch 요약과 실내 달리기 경사 테스트를 통과했다. 페어링 기기가 Watch 앱을 제거한 실행은 기기 로그로 확인했다. 전용 Watch에서 마지막 세트 메뉴가 다음 운동의 Start를 가리는 상태를 재현하고 수정했다. 마지막 실행에서 메뉴가 닫히고 Start를 눌러 첫 세트 입력으로 이동했다. [Watch 다음 운동 캡처](../../design/phone-design-map/actual/watch/images/S14.png)
