---
topic: 천국의 계단 자동 층수 추정
date: 2026-12-12
status: approved
confidence: medium
related_solutions: [../solutions/healthkit/flights-climbed-tracking.md, ../solutions/healthkit/2026-03-05-watch-cardio-step-count-collection.md]
related_brainstorms: [../brainstorms/2026-03-03-stair-climber-flights-tracking.md]
---

# 천국의 계단 자동 층수 추정

## Context

Watch는 운동 빌더에서 걸음과 층수를 이미 수집한다. 기존 진행 화면에는 레벨만 표시하며 종료 요약과 iPhone 상세는 측정 층수가 들어올 때 값을 표시한다. 사용자가 확인한 시안은 운동 시작과 함께 추정치를 보여주고, 종료 뒤 계기판 수치로 바로잡을 수 있게 한다.

## Requirements

- Watch 천국의 계단 진행 중 걸음 표본으로 자동 추정한다. 16칸/층을 가정한 출처와 미수신 상태를 표시한다. 실제 계단과 다른 운동에는 적용하지 않는다.
- Watch 종료 요약, iPhone 로컬·HealthKit 연결 상세에서 값과 출처를 유지한다. 새 표본과 수동 수정은 원본 센서 층수와 별개이며 일일 HealthKit 층수에는 쓰지 않는다.
- 기존 기록, 운동 종료·일시정지 및 저장 흐름을 보존한다. 이미 저장된 로컬 운동은 기록 식별자로 갱신한다. 이전 장치에서 받은 완료 메시지도 읽을 수 있어야 한다.

## Approach

운동에 귀속된 걸음 표본을 기존 수집 경로에서 사용하고, 기존 HealthKit 층수와 별개의 DUNE 값으로 저장한다. 추정치와 계기판 수정에는 출처를 남긴다. 최종 HealthKit 운동 값이 있으면 추정치보다 우선하고 사용자가 확인한 계기판 값은 별도로 보존한다. 16칸은 StairMaster 8Gx의 공개 기준을 시안에 차용한 값이다. [제조사 매뉴얼](https://fitnessengros.dk/media/51/87/c9/1669989786/Owners%20manual%208%20GX.pdf?ts=1727943214#page=17) · [HealthKit 층수](https://developer.apple.com/documentation/healthkit/hkquantitytypeidentifier/flightsclimbed)

| 대안 | 결정 |
| --- | --- |
| HealthKit 층수만 의존 | 센서 값이 없는 제자리 기구에 걸음 기반 추정을 추가 |
| 레벨과 시간으로 계산 | 모델별 실제 속도가 필요한 별도 기능 |
| 기구 연동을 먼저 요구 | 연동 없이 시작하고 받은 표본을 사용 |
| 표시값을 기존 층수 필드에 덮어쓰기 | 측정값과 추정·계기판 수정을 분리 |

## Affected Files

| 경로 | 변경 |
| --- | --- |
| DUNE/Domain/Models/WorkoutActivityType.swift | 기구 분류 및 공유 추정·출처 모델 |
| DUNEWatch/Managers/WorkoutManager.swift, DUNEWatch/Views/Cardio/CardioMainMetricsPage.swift | 운동 표본, 미수신·추정·측정 표시 |
| DUNEWatch/Views/SessionSummaryView.swift | 결과 표시, 계기판 입력 및 저장 |
| DUNE/Data/Persistence/Models/ExerciseRecord.swift, DUNE/Data/Persistence/AppOwnedBackup.swift | 별도 지표 저장·백업 |
| DUNE/Domain/Models/WatchConnectivityModels.swift, DUNEWatch/Helpers/WatchWorkoutRecordBuilder.swift, DUNE/App/DUNEApp.swift | 하위 호환 및 원래 기록의 병합 |
| DUNE/Presentation/Exercise/{CardioWorkoutDetailSection,ExerciseSessionDetailView,HealthKitWorkoutDetailView}.swift | iPhone 저장 상세 표시와 계기판 수정 |
| Shared/Resources/Localizable.xcstrings, DUNEWatch/Resources/Localizable.xcstrings | 실제 카탈로그 소유권에 맞춰 en·ko·ja |
| DUNETests, DUNEWatchUITests, DUNEUITests | 기존 대상에 추가한 선택 검증 |
| docs/design/{layout-map,theme-map,phone-design-map/actual} | 승인 시안과 영향 화면의 새 캡처 |

## Implementation Steps

1. 층수 선택, 경계와 수동 수정의 최신값 판정을 구현하고 단위 조건을 검증한다.
2. WorkoutManager 수집·복구·종료와 Watch 진행/요약을 연결한다. 미수신, 320걸음, 1,280걸음, 실제 층수, 계기판 수정에 대한 선택 테스트를 작성한다.
3. 완료 메시지와 재수신을 통해 iPhone의 동일 운동만 갱신한다. Activity 상세에서 출처를 표시하고 로컬 운동의 계기판 수정이 저장되는지 확인한다.
4. 번역 포맷과 변경 화면에 연결된 시안/실제 맵을 갱신한다.

## Edge Cases

| 조건 | 처리 |
| --- | --- |
| 표본 없음 또는 중복 | 추정값 없음, 누적값은 합산하지 않음 |
| 1~15걸음 | 1층 미만 |
| 뒤늦은 관측 층수 | 유효한 실제 층수 우선 |
| 일시정지 및 세션 복구 | 정지 중 누적걸음 제외를 검증하고 구간 구분을 잃으면 추정하지 않음 |
| 동일 Workout ID 재수신 | 현재 값과 병합하고 오래된 수정으로 되돌리지 않음 |
| 연결된 로컬 기록이 없는 외부 운동 | 원본 조회를 보존하고 추정치나 새 운동을 자동 생성하지 않음 |

## Testing Strategy

- 실제 PR 기준은 origin/main. UI scope planner는 라이브 Watch C10, 종료 F07, iOS W27·W28 연결 상세의 selector를 찾기 위한 참고다.
- Domain 계산·소스 우선 순위·오래된 DTO에 대한 iOS 선택 단위 검사, Watch 진행·종료와 iOS 기록 수정의 선택 XCTest 및 PNG를 전용 기기에서 순차 수집한다.
- 동일 검증을 빌드 증거로 재활용한다. 한 worktree의 무거운 실행은 하나만 유지하고 기존 표준 실행기의 deadline을 사용한다.
- 실제 Watch에서 센서 표본이 들어오는 빈도와 기구 호환은 시뮬레이터 시드와 구분한다.

## Risks

- 고정 환산 기준, 손잡이 사용, 뒤늦게 수신한 표본은 오차를 만들 수 있다. 결과에 추정 출처를 표시한다.
- 동기화 재시도가 신규 수정의 중복 저장이나 과거 값 회귀를 만들지 않아야 한다.
- 읽기 전용 운동 상세에는 수정 행동을 노출하지 않는다. 기존 데이터의 optional 필드는 비어 있는 상태에서 정상적으로 읽혀야 한다.
