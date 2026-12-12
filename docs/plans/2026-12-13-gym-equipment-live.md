---
topic: gym-equipment-live
date: 2026-12-13
status: approved
confidence: medium
related_solutions: [docs/solutions/architecture/2026-12-12-gymkit-record-provenance.md, docs/solutions/healthkit/flights-climbed-tracking.md]
related_brainstorms: [docs/brainstorms/2026-03-03-stair-climber-flights-tracking.md]
---

# 운동 기구 실시간 연결과 GymKit 기록 보충

## 목표

활동의 운동 메뉴에서 Bluetooth FTMS 계단 기구를 연결하고 운동을 시작한다. iPhone과 Watch는 유효한 층수와 연결 상태를 표시한다. GymKit 안내에서는 방금 끝낸 운동을 다시 확인하고, 가져온 계단 운동의 층수가 없으면 W28에서 계기판 값을 보충한다. 기준은 원격 main `edccf0e10`이며 원본 시안은 `a7a713ea1`이다.

## 구현 및 영향 파일

1. DUNE Domain과 Data에서 FTMS Step Climber 및 Stair Climber 알림의 층수를 읽고 Core Bluetooth 연결 상태를 관리한다. 탐색은 사용자 진입 시에 시작하고, 선택된 기구 한 대에 연결한다. 재연결과 새 세션을 구분하고 More Data·짧은 패킷·미수신을 처리한다. 제어 명령을 발행하지 않는다. DUNE Info.plist와 현지화에 Bluetooth 목적을 등록한다.
2. WorkoutMenuView와 운동 화면에 기구 선택, 기구 없이 시작, 시간·심박과 연결 상태, 마지막 층수 및 재연결을 연결한다. WatchSessionManager와 WatchConnectivityManager는 최신 세션에 한해 층수와 연결 상태를 전송한다. Watch CardioMainMetricsPage는 기존 Watch 운동과 측정을 유지한다.
3. WorkoutMenuView의 GymKit 안내는 다시 확인 버튼으로 WorkoutQueryService에서 최근 운동을 재조회한다. 확인된 GymKit 기록만 결과로 제시하고, 비어 있음과 실패를 구분한다. HealthKitWorkoutDetailView와 CardioWorkoutDetailSection의 기존 층수 편집기를 사용해, 로컬 레코드 없는 W28에도 UUID별 보충값을 저장한다. 건강 원본과 유효한 실측값을 유지한다.
4. 변경된 문구의 영어·한국어·일본어 카탈로그를 갱신한다. 레이아웃과 테마 맵에 원안을 보존한다. 실제 화면 맵은 운동 메뉴, W23·W24·W28 및 Watch C10에서 영향 기기별 새 앱 캡처로 갱신한다.

## 대안과 위험

- 별도 FTMS 수신기를 기존 운동 진행과 연결한다. Apple 시스템 연결을 인수하거나 운동 시작·정지 및 저항을 원격 제어하는 절차는 범위 밖이다.
- 정상값이 사라지거나 연결이 끊기면 마지막 수신값 상태를 표시한다. 기구 종류, 활성 운동 식별자와 타임스탬프를 검사해 재연결 또는 지연 전달이 다른 운동을 수정하지 않게 한다.
- 외부 W28 보충은 Apple 건강 표본을 재작성하거나 가짜 운동을 생성하지 않는다. 같은 UUID만 수정하고 읽기 전용 경로에서는 편집을 막는다. HealthKit 운동이 전달되기 전이나 읽기 접근이 없으면 합성 기록을 제시하지 않는다.

## 검증

- FTMS 패킷 디코딩 및 연결 상태 수명, Watch 전달의 세션 격리, W28 저장·재개와 유효한 기구 측정 우선, 운동 재조회 결과와 실패를 단위 검증한다.
- iOS와 watchOS 빌드 후 변경된 화면의 focused XCTest를 실행한다. Bluetooth fixture로 연결·끊김·재연결과 기구 없이 시작을 확인하고, GymKit fixture로 기록 대기·재조회·층수 보충을 확인한다. 영향받는 iPhone·iPad·Duo 및 Watch 캡처를 수집한다.
- 호환 기구가 있으면 계기판과 수신층수, Watch 심박 지속, 재연결을 대조한다. 실기기가 없으면 실측 범위를 완료로 기록하지 않는다.
- 공지 대상이다. 검증된 실제 화면과 사용 경로를 준비한다.

[Bluetooth SIG FTMS](https://www.bluetooth.com/specifications/specs/fitness-machine-service-1-0-1/) · [Core Bluetooth](https://developer.apple.com/documentation/corebluetooth/cbcentralmanager)
