---
tags: [workout, calories, met, healthkit, timing]
topic: workout-active-calories
date: 2026-11-30
category: plan
status: approved
confidence: high
related_solutions: [2026-03-30-watch-strength-calorie-estimation, 2026-09-20-workout-and-habit-audit-fixes]
related_brainstorms: [2026-03-07-non-distance-cardio-level-model]
---

# 운동 활동 칼로리와 시간 정확도 개선

## Context

운동별 감사에서 기본 MET 추정이 안정 시 소모분을 포함한 채 HealthKit 활동 에너지에 저장되고, iPhone 유산소의 체중이 70kg으로 고정되며, 복합운동의 종목별 시간이 겹치는 것을 확인했다. 현재 템플릿 진입점은 종목마다 새 세션을 만드는 컨테이너이며 공통 세션의 휴식 기록 수정만 적용한다. Watch는 센서 활동 kcal을 우선하지만 근력 세션 총량을 종목 수로 분할한다. 최초 베이스는 `fc0f9d109`다. 검증 중 트레드밀 경사 PR이 `a6dd4f56f`로 머지되어, 경사 계산과 활동 kcal 대체값을 함께 검증했다.

## Requirements

- 신규 MET 추정에서 안정분을 한 번 제외하고, 기존 Watch/HealthKit 활동값과 이미 저장된 이력은 원값을 유지한다.
- iPhone 유산소와 Watch 자체 추정은 사용할 수 있는 체중을 반영한다. 일시정지와 중복 종목 시간은 칼로리에서 제외한다.
- 확보된 입력에 대응하는 운동별 기준을 적용한다. 계단·일립티컬의 저항 레벨은 기기 공통 출력으로 환산하지 않는다. 실측 파워·영법·장비 모델·간접열량측정 데이터가 필요한 종목은 감사 자료에 다음 검증 조건을 남긴다.
- 저장 모델과 동기화 형식을 유지한다. 초안은 새 타이밍 필드가 없어도 복구할 수 있게 한다.

## Approach

공유 MET 서비스에서 순 활동량을 계산한다. 트레드밀은 거리와 경사 이력으로 ACSM 순 활동량을 계산한다. 야외 걷기·달리기는 유효한 GPS 페이스에 Compendium을 적용한다. 기기 파워나 영법을 모르는 경우 운동 유형의 기본 MET를 적용한다. iPhone 복합운동은 실제로 선택된 각 운동의 시간을 누적한다. 단독 세션과 현재 템플릿은 공통 기록 화면에서 실제 타이머로 확인한 세트 휴식과 입력한 수행시간을 계산에 이용한다. Watch 센서 활동 kcal은 그대로 보존하고 종목별 시간 데이터의 신뢰도에 따라 배분을 결정한다.

| 대안 | 판단 |
|---|---|
| 내보낼 때만 안정분 차감 | 로컬 요약과 HealthKit의 동일 운동 수치가 달라진다. 계산 단계에서 활동값을 만든다. |
| 과거 모든 기록 일괄 보정 | 원래의 체중·구간과 Watch 센서 출처를 온전히 복구할 수 없어 기존 저장값은 유지한다. |
| 기기 레벨을 일률적으로 와트로 변환 | 장비 간 저항·속도 대응이 검증되지 않았다. 레벨은 기록에 보존한다. |

## Affected Files

| File | Change |
|---|---|
| `DUNE/Domain/UseCases/CalorieEstimationService.swift` | 공유 활동 kcal 및 검증된 운동 강도 기준 |
| `DUNE/Presentation/Exercise/CardioSession/CardioSessionViewModel.swift` | 설정 체중과 야외 페이스 사용, 레벨 기반 kcal 배율 제거 |
| `DUNE/Presentation/Exercise/{WorkoutSession,CompoundWorkout,RestTimer}*.swift` | 종목별 타이밍, 세트 휴식·수행시간, 초안 호환 |
| `DUNEWatch/Managers/WorkoutManager.swift`, `DUNEWatch/Views/SessionSummaryView.swift` | Watch 체중 및 센서·대체 추정 처리 |
| `DUNETests/`, `DUNEWatchTests/` | 신규 활동 에너지와 시간 경계 회귀 |
| `docs/reviews/2026-11-30-workout-calorie-*`, `docs/solutions/` | 감사 기록 이관 및 후속 검증 기록 |

## Implementation Steps

1. 동일한 70kg·30분·3.5 MET fixture로 기준 코드의 122.5 kcal를 재현하고 활동량 기대값 87.5 kcal을 고정한다.
2. 공유 산식과 iPhone 유산소 입력을 적용하고 50·70·90kg, 느린/빠른 페이스, 장비 레벨, 미확인 입력을 검증한다.
3. 종목 전환과 초안 복구 시 겹치는 시간이 생기지 않게 하고, 실제 세트 시간과 휴식을 우선한다. 완료 종목 저장 시간을 합산해 전체 운동 시간과 비교한다.
4. Watch 센서값과 MET 경로를 검증하고 코드에서 확보할 수 없는 실측 항목을 문서에 남긴다.

## Testing Strategy

- 동일 Swift fixture로 기준과 수정본을 실행한다. iOS의 `CalorieEstimationTests`, `CardioSessionViewModelTests`, `WorkoutSessionViewModelTests`, `TemplateWorkoutViewModelTests`, `CompoundWorkoutViewModelTests` 중 변경 동작의 selector를 사용한다.
- Watch 빌드 또는 기존 단위 타깃 실행으로 공유 산식 및 요약 저장 호출부 컴파일을 확인한다.
- 사용자 조작과 배치는 유지한다. 기존 UI 경로의 요약 수치 표시가 영향받으므로 판정기와 테스트 fixture를 확인하고 변경된 동작을 증명할 수 있는 좁은 selector만 선택한다.
- 검증용 시뮬레이터는 이 작업 공간의 전용 기기만 사용한다. 생리학적 정확도와 Apple 건강 실기기 재수입은 별도 증거가 필요하다.

## Edge Cases and Risks

| Case | Handling |
|---|---|
| 센서·체중·거리 누락 | 허용 범위의 사용자 설정/기본 체중 및 운동 유형 MET를 사용한다. |
| 음수·비유한 휴식값, MET 1 이하 | 비정상 입력을 거부하고 안정 수준에서 활동 kcal이 음수가 되지 않게 한다. |
| 사용자가 이전 종목으로 되돌아감 | 종목 시간을 이어서 누적하며 한 시점에 한 종목만 시간을 센다. |
| 구버전 초안 | 저장 당시 경과 구간을 완료 세트 수에 비례해 복구하고, 앱이 닫혀 있던 시간은 합산하지 않는다. |
| Apple Health 기록 중복 | 읽은 센서값을 다시 변환하지 않고 기존 ID 기반 연결과 저장 단위를 유지한다. |
