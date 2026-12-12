---
topic: gymkit-system-detection
date: 2026-12-12
status: approved
confidence: medium
related_solutions: [docs/solutions/healthkit/flights-climbed-tracking.md]
related_brainstorms: [docs/brainstorms/2026-03-03-stair-climber-flights-tracking.md]
---

# iPhone·Apple Watch GymKit 기구 감지와 운동 출처

## 목표

두 기기에서 호환 운동 기구에 가까이 대는 경로를 DUNE 운동 메뉴에서 안내한다. 운동 종료 후 Apple 건강 운동 상세 W28에 확인된 GymKit 출처를 표시한다.

## 요구와 접근

- iOS 27 피트니스의 시스템 연결 안내에서 ‘계속’과 운동을 선택하고 기구에서 시작한다. Watch는 운동 기구 감지를 켜고 리더기에 가까이 댄 뒤 연결 피드백을 확인하고 기구에서 시작한다.
- 앱에서 볼 수 있는 건강 기록은 기존 HealthKit 조회·기록 변경 감지와 목록 경로를 재사용한다. 물리 감지 및 연결은 Apple 시스템이 처리한다. 현재 공개 SDK에는 타사 앱이 GymKit 근접 이벤트를 전달받아 자체 운동 세션에 붙이는 API가 없다.
- Apple 시스템이 작성한 운동에 단위에 맞는 유효한 GymKit 전용 메타데이터가 있으면 출처를 표시한다. 층수나 실내 운동 여부는 연결 판정에 사용하지 않는다. 권한을 통해 들어온 실제 층수는 기존 운동 단위 통계 우선순위를 따른다.
- 최신 요청은 두 기기의 GymKit 자동 감지다. 프로토타입에서 비교용으로 다룬 Bluetooth FTMS 장비 스캔/실시간 세션은 이 구현의 선행 조건이 아니다.

## 대안

| 방법 | 판단 |
|---|---|
| Apple의 기구 감지 + HealthKit 기록 조회 | 기존 시스템 연결과 운동 기록 경로를 모두 사용한다. |
| DUNE 자체 GymKit 감지 | 공개 이벤트와 실시간 세션 연결 API가 없다. |
| Bluetooth FTMS 스캔 | 별도 프로토콜이며 기구의 공개 FTMS 제공 여부가 필요하다. |

## 영향 파일과 작업 순서

1. `WorkoutSourceClassifier.swift`, `WorkoutQueryService.swift`, `HealthMetric.swift`, `HealthKitManager.swift`에서 출처 근거를 검증하고 기존 WorkoutSummary 모델을 확장한다. 예전 JSON에서 필드가 없는 경우와 기존 쿼리/위젯 등 소비자를 확인한다.
2. `WorkoutMenuView.swift`, `WatchWorkoutMenuView.swift`, `HealthKitWorkoutDetailView.swift`에 안내와 출처 라벨을 추가한다. Shared와 Watch 문자열 카탈로그에 영어·한국어·일본어를 등록한다.
3. 기존 테스트 파일에 출처 판정, 이전 기록 복원, 운동 메뉴 진입 및 출처 라벨 검사를 추가한다. 디자인맵과 변경 화면의 실제 캡처를 동기화한다.

## 엣지 케이스와 위험

| 경우 | 처리 |
|---|---|
| iOS 26 또는 iPad | 동일한 Watch 경로를 안내하고 iPhone 감지 방법은 iOS 27 조건과 함께 제공한다. |
| 출처·메타데이터가 확인되지 않음 | 운동과 이미 저장된 수치를 표시하고 GymKit 출처 라벨은 생략한다. |
| 타사 앱에서 GymKit 키를 복사했거나 값/단위가 잘못됨 | GymKit 출처로 분류하지 않는다. |
| 기구가 층수를 내보내지 않음 | 없는 값을 0층으로 대체하지 않는다. 연결 표시와 층수 표시를 독립적으로 처리한다. |
| Apple 시스템의 신규 기구·OS 기록 차이 | 문서와 단위 테스트를 기구 실측으로 간주하지 않는다. 실제 운동의 출처와 메타데이터가 없는 모델은 확인 대기다. |

## 검증

- iOS의 분류 및 Codable 호환 단위 검사. 테스트 fixture의 양성·음성 사례를 검증한다.
- iPhone 운동 메뉴 → GymKit 안내 및 건강 운동 상세 W28 출처 검사, Watch 운동 메뉴 → GymKit 안내 검사. 실제 영향을 받은 iPad·Duo·Watch에서도 해당 상태 PNG를 수집하고 화면 맵에 출처를 적는다.
- 물리 기구에서 기기별 감지, 운동 저장, HealthKit 표본 수신 및 DUNE 표시를 따로 확인한다. Simulator는 DUNE 화면 상태만 재현할 수 있다.
- 연락 가능한 실물이 확인되기 전에는 기구 실측을 미검증으로 표시한다.

[Apple iPhone 연결](https://support.apple.com/ko-kr/guide/iphone/ajr140mppfx5/ios) · [Apple Watch 연결](https://support.apple.com/ko-kr/guide/watch/apd15b0268fd/27/watchos/27) · [HealthKit 운동 메타데이터](https://developer.apple.com/documentation/healthkit/workout-metadata-keys)
