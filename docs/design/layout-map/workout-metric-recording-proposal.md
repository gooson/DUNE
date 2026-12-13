---
tags: [workout, watchos, healthkit, stairs, cardio, design]
date: 2026-12-12
category: brainstorm
status: draft
---

# 운동 지표 기록 · 천국의 계단과 유사 사례

[종목·수신 상태를 바꿔 보는 iPhone·Watch 시안](../theme-map/themes/dune-workout-metric-recording.html)

## 층수가 빠지는 경로

- **수집** — Watch 라이브 빌더는 `flightsClimbed` 수집을 이미 활성화한다. 실내 계단 기구는 사용자의 높이가 거의 바뀌지 않으므로 센서가 계기판의 누적 층수를 대신 셀 수 없다. HealthKit은 호환 GymKit 기구에서 층수를 받을 수 있다. Apple 운동 앱의 기구 연결은 DUNE 자체 세션의 기구 연동과 별도로 검증한다. [Apple 층수 데이터](https://developer.apple.com/documentation/healthkit/hkquantitytypeidentifier/flightsclimbed) · [Apple Watch 기구 연결](https://support.apple.com/en-euro/guide/watch/apd15b0268fd/watchos) · [현재 Watch 수집 코드](../../../DUNEWatch/Managers/WorkoutManager.swift)
- **빠진 계산 경로** — Watch 빌더는 운동 중 `stepCount`도 활성화한다. 현재 두 표본을 별도 값으로 읽고 종료 요약은 층수 값만 표시하므로, 걸음만 도착하는 운동은 층수가 비어 보인다. [Watch 종료 요약](../../../DUNEWatch/Views/SessionSummaryView.swift)
- **Watch 종료와 동기화** — 라이브 콜백이 받은 양수는 Watch 저장 모델과 WatchConnectivity DTO까지 이어진다. 종료 후 콜백은 차단되며, 최종 HKWorkout에서 늦게 도착한 층수를 다시 읽어 Watch 로컬 값에 반영하는 경로는 없다. 종료 시 늦은 표본이 들어오는 경우 HKWorkout과 Watch 요약의 층수가 달라질 수 있다. iPhone 수신의 기존 UUID 분기는 보통 강도/회고만 조정한다. 같은 기록에 층수 업데이트를 보내려면 기록 식별자·지표 출처를 기준으로 멱등 갱신하는 경로가 필요하다. [Watch 저장](../../../DUNEWatch/Views/SessionSummaryView.swift) · [DTO 생성](../../../DUNEWatch/Helpers/WatchWorkoutRecordBuilder.swift) · [iPhone 수신](../../../DUNE/App/DUNEApp.swift)
- **iPhone에서 시작한 기록** — 기기의 움직임 표본에서 층수를 얻으면 DUNE 파일에는 층수를 저장한다. 현재 HealthKit 작성기는 층수 표본을 추가하지 않으며 실제 상승 메타데이터가 없는 경우에만 층수 곱하기 3m를 상승 메타데이터로 쓴다. HealthKit 가져오기는 별도의 층수 통계를 읽는다. 따라서 로컬 기록 연결 없이 Apple 건강 기록만 다시 가져오면 동일한 층수가 보존되지 않을 수 있다. [움직임 표본](../../../DUNE/Data/Motion/MotionTrackingService.swift) · [HealthKit 작성](../../../DUNE/Data/HealthKit/WorkoutWriteService.swift) · [HealthKit 조회](../../../DUNE/Data/HealthKit/WorkoutQueryService.swift)
- **표시** — W27·W28의 유산소 상세는 양수 층수에만 행을 그린다. W28은 연결된 로컬 값이 존재하면 HKWorkout의 값보다 먼저 고른다. 양수 검증은 이후 화면에서 수행하므로 비정상 로컬 값이 유효한 HealthKit 값의 표시를 가릴 수 있다. 공유 기준은 각 값을 먼저 검증하고 출처를 해석한 뒤 선택하는 방식으로 제안한다. [W27](../../../DUNE/Presentation/Exercise/ExerciseSessionDetailView.swift) · [W28](../../../DUNE/Presentation/Exercise/HealthKitWorkoutDetailView.swift) · [상세 지표](../../../DUNE/Presentation/Exercise/CardioWorkoutDetailSection.swift)

## 종목별 화면과 상태

| 운동 | 확인한 동작 | 진행 · 종료 · 저장 상세 |
|---|---|---|
| 천국의 계단 | 진행 화면은 레벨 위주이며 종료에 층수가 없으면 대시가 보인다. 수집한 걸음을 층수로 환산하지 않는다. | 시작 즉시 걸음 추정 → 기구 층수가 확인되면 실제 값 표시 → 종료·iPhone 상세에서 출처 확인 및 선택 수정 |
| 실제 계단 | 기구와 같은 계단 분류를 공유한다. 레벨을 쓰지 않는 경우 러닝 거리·페이스 프로필을 사용한다. | 실제 오른 층수와 수신된 걸음 → 종료·상세에서도 동일 단위 → 계기판 입력 없음 |
| 러닝머신 | 미수신 거리도 0.00 km로 보인다. 경사도 기반 누적 상승 계산이 있다. | 수신 거리와 입력 경사도 → 상승량에 ‘추정’ → 야외 GPS 상승과 출처 구분 |
| 실내 자전거 | 평균 활동 페이스에서 계산한 속도를 별도 평균 표기 없이 표시한다. | 시간·심박과 장비 거리 → 활동시간 기준 평균 속도 → 속도 센서가 있을 때에만 현재 속도 제공 |
| 로잉 | Watch에 러닝 단위를 적용한다. iPhone 운동 요약에 로잉 거리 추출이 없다. | 수신 거리 m → 500m당 평균 페이스 → 실제 표본이 있는 운동만 표시 |
| 일립티컬 | 러닝 프로필을 공유하므로 걷기·달리기 계열 거리·페이스와 섞일 여지가 있다. | 기본 시간·심박 → 장비 거리 출처가 확인될 때만 거리 표시 → 계기판 거리 수신 여부를 기기별 확인 |
| 수영 | Watch 메인과 보조 화면의 거리·페이스 단위가 다르다. 수영 스트로크의 앱 표시 경로가 확인되지 않았다. | m·100m당 페이스를 일관되게 표시 → 유효한 스트로크 표본은 별도 지표로 저장 |
| 스키·휠체어 | Watch 복구에서는 전용 거리 유형을 확인하지만 실시간 콜백·iPhone 요약은 걷기/달리기·사이클·수영 거리만 읽는다. | 종목별 거리 유형을 시작·진행·복구·상세에서 일관되게 선택 → 휠체어 밀기 횟수는 따로 검증 |

현재 Watch의 종목 분류와 거리/페이스 표시를 확인했다. 기구별 연동·센서 제공은 지원 데이터 유형과 별도로 실측할 항목이다. [Watch 종목 지표](../../../DUNEWatch/Views/Cardio/CardioMetricProfile.swift) · [Watch 기본 화면](../../../DUNEWatch/Views/Cardio/CardioMainMetricsPage.swift) · [Watch 보조 화면](../../../DUNEWatch/Views/Cardio/CardioSecondaryPage.swift) · [Apple HealthKit 데이터 유형](https://developer.apple.com/documentation/healthkit/data-types)

## 배치와 저장 제안

iPad의 계기판 입력 시트는 큰 높이로 열리고 저장 버튼은 숫자 입력칸 오른쪽에 놓인다. 숫자 줄이 있는 전체 너비 키보드를 표시하고, 키보드가 펼쳐진 상태에서 바로 저장할 수 있다.

2026-12-13 레벨 기반 계산을 C10·F07·W27·W28의 기존 층수 행에 적용한다. 레벨별 활동 시간이 충분할 때 `추정 층수` 아래에 `PowerMill 기준`을 표시한다. 기구 수신값과 계기판 입력은 각각 기존 측정·입력 상태를 사용한다. 시작 구간의 레벨이 누락되면 걸음 기준을 표시한다. [적용과 검증 계획](../../plans/2026-12-13-stair-level-floor-estimate.md)

1. **Watch C10 및 유산소 진행** — 천국의 계단을 시작하면 해당 세션의 유효한 활동 구간 걸음을 바탕으로 자동 추정한다. 큰 경과 시간 아래에 현재 레벨과 층수를 배치한다. 계기판 층수가 확인되면 그 값을 우선 표시한다. 걸음으로 계산하는 동안에는 ‘추정 층수’와 근거를 표시한다. 걸음이 아직 들어오지 않으면 ‘걸음 감지 중’을 표시한다. 목표 레벨과 사용자가 기록한 레벨은 기존 인터벌·레벨 편집 흐름을 따르며 기구 속도 값으로 취급하지 않는다.
2. **Watch F07 및 iPhone W25 요약** — 16칸/층은 모델을 모르는 경우 시안에서 사용하는 기본 가정이다. 확인한 기구 모델에 환산 기준이 있으면 해당 값을 사용한다. 계산은 누적 걸음을 층당 칸 수로 나눈 뒤 완료한 층만 세며, 첫 층 미만은 별도로 표시한다. 1,280걸음이면 80층, 320걸음이면 20층 예시다. 종료 후 ‘층수 수정’으로 계기판 수치를 입력할 수 있다. 센서 표본이 없으면 빈 값으로도 저장할 수 있으며 1~9,999 정수의 계기판 층수를 나중에 입력할 수 있다. Watch는 Crown 조작과 큰 터치 대상을, iPhone은 숫자 키패드를 사용한다. 취소 시 원래 값과 출처를 유지한다. [16칸/층 모델 예시 · StairMaster 8Gx](https://fitnessengros.dk/media/51/87/c9/1669989786/Owners%20manual%208%20GX.pdf?ts=1727943214#page=17)
3. **iPhone W27·W28 상세** — 유산소 지표의 첫 행에 층수와 출처를 배치한다. 아직 값이 전달 중이라면 ‘동기화 중’, 확인 뒤 값이 없으면 ‘기록 없음’을 표시한다. 직접 입력한 값에는 ‘기구 계기판 직접 입력’을 붙인다. 외부에서 가져온 운동에는 HKWorkout UUID로 같은 DUNE 기록을 찾거나 보충 정보를 연결한다. 좁은 iPhone·Duo 접힘과 접근성 글씨에서는 한 열, iPad·Duo 펼침에서도 기존 카드 폭을 사용한다.
4. **기록 일관성** — 추정 층수와 직접 입력한 기구 층수는 출처를 붙여 DUNE 운동에 귀속하고 일일 활동 층수와 합산하지 않는다. 중복 기기 표본과 일시정지 중 표본을 걸음 추정에서 제외한다. 이미 들어온 운동 통계와 직접 입력이 모두 있는 경우 원본과 수정값의 출처를 보존하고 자동 합산·덮어쓰기를 피한다. 운동 종료 시 최종 빌더 표본을 재확인하고, WatchConnectivity·CloudKit·HealthKit 가져오기가 순서와 관계없이 같은 운동을 가리키는지 확인한다. 기존 운동은 원본이나 계기판에서 보완할 수 있다.

## 적용 순서와 확인 범위

- **먼저 층수** — 기구와 실제 계단을 분리하고 Watch 운동 중·종료·iPhone 상세에 같은 출처와 상태를 표시한다. 동일 운동을 미연동 기구·호환 기구·실제 계단에서 각각 수행해 계기판, 최종 HKWorkout, Watch 요약, iPhone 상세를 대조한다. 걸음이 없는 경우, 손잡이를 잡는 경우, 중간 일시정지, 뒤늦게 받은 기구 층수의 우선 표시, 수동 수정 후 재동기화를 확인한다.
- **다음 종목별 누락** — 수영 단위와 자전거 평균 레이블, 로잉·스키·휠체어 거리 추출을 검증한다. 일립티컬 기구 거리와 수영 스트로크는 데이터를 제공하는 원본으로 확인한다. 같은 활동에 여러 HealthKit 거리 유형이 들어올 때 잘못된 종목 거리나 거리 없는 0이 표시되지 않는지 비교한다.
- **화면** — Watch 40/46mm의 운동 중·종료·편집, iPhone의 요약·W27/W28 상세, 영향을 받는 iPad·Duo 폭, 큰 글씨와 VoiceOver를 적용 단계에서 확인한다. 현재 시안은 예시 데이터로 동작하며 사용자 운동 원본과 실기기 센서·동기화는 확인하지 않았다. [기존 Watch 실제 화면](../phone-design-map/actual/watch/index.html) · [기존 iPhone·Watch 운동 메뉴 실제 화면](../phone-design-map/actual/workout-menu-flow-2026-12-03/index.html)
