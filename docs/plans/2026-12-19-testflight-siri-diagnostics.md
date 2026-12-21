---
topic: TestFlight Siri diagnostics
date: 2026-12-19
status: implemented
confidence: medium
related_solutions:
  - docs/solutions/architecture/2026-12-12-watch-running-iphone-headphones.md
  - docs/solutions/healthkit/background-notification-system.md
related_brainstorms: []
---

# Implementation Plan: TestFlight Siri diagnostics

## Context

사용자가 [진단 메뉴 시안](../design/layout-map/testflight-siri-diagnostics.html)을 승인하고 `$run`으로 구현·검증·출시 흐름을 요청했다. 운동을 시작하지 않고 실제 iPhone·Watch에서 Siri 알림 읽어주기, 화면 표시, 진동과 알림음을 비교한다.

## Requirements

- 설정의 `진단` 진입 및 실제 실행을 검증된 TestFlight sandbox 설치 환경으로 제한한다. 일반 App Store 및 미확인 환경은 닫는다. 개발 빌드의 접근은 명시적인 시뮬레이터 UI 테스트 인자로 제한한다.
- iPhone과 연결된 Watch에서 각각 합성 문장의 로컬 알림을 생성한다. 일반/긴급, 알림음, 즉시/10초/20초, 전경 표시 정상/소리만/없음 옵션을 지원한다.
- 대상별 알림 설정 상태, 요청 수락/예약 시각/실패, 수동 관찰 5개 항목을 기록한다. 알림 요청·배달과 Siri 발화는 구분한다.
- 실제 건강·운동 데이터나 앱 일반 알림함을 변경하지 않는다. 예약 취소와 테스트 알림만 정리, 결과 복사 및 제한된 로컬 이력을 제공한다.
- 기존 설정 허브·테마·현지화·접근성 원칙을 따르고 영향 화면의 디자인맵을 갱신한다. 일반 사용자 대상 새 기능 공지 제외(진단 메뉴).

## Approach

검증된 `AppTransaction.shared`의 sandbox 환경으로 런타임 허용 여부를 결정한다. `UNUserNotificationCenter` 및 기존 `WCSession` immediate message/reply를 사용해 대상별 결과를 받는다. [Apple 알림 읽어주기](https://support.apple.com/ko-kr/102536) · [Apple AppTransaction environment](https://developer.apple.com/documentation/storekit/apptransaction/environment) · [Apple WCSession](https://developer.apple.com/documentation/watchconnectivity/wcsession).

| 대안 | 판단 |
|---|---|
| 기존 TTS 경로 변경 | 실제 Siri 낭독 연구가 불가능하고 운동에 영향 |
| 알림만 사용하는 수동 테스트 | 채택. 대상별 API와 실제 관찰을 독립 기록 |
| APNs 서버 | 로컬 알림으로 목적 충족 |
| DEBUG-only | TestFlight Release 빌드에서 노출되지 않음 |

## Affected files

- `Shared/SiriNotificationDiagnostics.swift` (공유 gate, 요청/응답, 설정 변환, 로컬 알림 API)
- `DUNEWatch/WatchConnectivityManager.swift`, `DUNEWatch/WatchPlanNotificationDelegate.swift`, `DUNE/App/AppNotificationCenterDelegate.swift` (전용 request/reply 및 알림 delegate 격리)
- `DUNE/Presentation/Settings/SettingsView.swift`, `DUNE/Presentation/Settings/SiriDiagnosticsView.swift` (설정 경로, 진단 화면/기록)
- `DUNE/project.yml`, iPhone·Watch entitlements 및 두 문자열 카탈로그 (공유 코드, 긴급 알림 capability, 기존 앱의 영어·한국어·일본어)
- `DUNETests/SiriNotificationDiagnosticsTests.swift`, `DUNEUITests/Full/SiriDiagnosticsUITests.swift` (gate/model/알림/전경·결과 및 경로 검증)
- 승인 시안/레이아웃 맵/실제 캡처 및 검증 기록.

## Implementation Steps

1. 공유 gate/모델/서비스와 watchOS WCSession 분기. 전용 ID와 category/foreground options, 요청 범위 검증, 단일 pending, 결과·취소/정리. 일반 delegate 기본 분기 보존. 샌드박스 검증 실패 시 닫힘.
2. 설정 진입과 진단 상세, iPhone 직접 실행과 Watch immediate request/reply, 상태·옵션·예약 취소·수동 관찰·기록. UI 테스트용 노출은 전용 인자, 필요 시 시스템 API 대체 fixture는 DEBUG simulator에서만.
3. 프로젝트·entitlement·문자열 카탈로그와 테스트 통합. 변경 문자열은 formatter manual 검증. 영향을 받는 iPhone, iPad와 Duo 외부/내부의 설정 화면 캡처를 동일 테스트에서 수집한다. 별도 Watch 화면 추가 없음.

## Edge Cases

| Case | Handling |
|---|---|
| 권한 거부·읽어주기 끔·미지원 | 읽어온 실제 값, 알림 권한 거부 시 예약 미수행, 읽어주기 꺼짐은 대조 실험 가능 |
| Watch 미연결/응답 손실 | 명확한 연결/응답 불명 상태, 자동 재발송 없음, 원래 ID로 취소/정리 |
| 예약 중 중복 요청 | 대상에서 전용 pending 확인 및 동시 요청 직렬화, UI 중복 실행 막음 |
| 알림 누락/취소/지연 | 실제 예약 및 관찰 상태 구분, 테스트 대상과 예약 ID 보존 |
| production/Xcode 환경 | production/unverified 닫힘. DEBUG simulator 명시적 테스트 인자만 예외 |
| 앱 전경 | 전용 진단 알림을 분기하고 일반 알림 routing 그대로 유지 |

## Testing Strategy

- Unit selector `SiriNotificationDiagnosticsTests`: gate, 설정/옵션, 알림 content/presentation/namespace, 요청/응답 코드화, 결과 상태/합성 값. Watch target compilation과 관련 delegate 코드 검증.
- iOS UI selector `SiriDiagnosticsUITests`: release-like 숨김 및 DEBUG simulator 지정 경로 노출, 구성·예약/결과 상태·조건별 처리, 실제 화면 캡처. iPad/Duo 설정 허브가 공통 상세 열을 사용하므로 영향 화면의 캡처 확인.
- 표준 실행기 한 번에 하나만 실행. build는 900초, targeted unit/UI 1200초, job 2, 병렬 테스트 off. `plan-ui-tests.py --base main` 판정은 변경 소비자 분석 후 selector 확정. 전체 회귀는 요청되지 않음.
- 실제 TestFlight 배포 설치 여부, Siri 음성, 표시·음량·진동은 사용자의 실제 기기에서 진단 메뉴로 시험한다. 시뮬레이터 성공을 실제 Siri 낭독으로 보고하지 않는다.

## Risks

| Risk | Mitigation |
|---|---|
| TestFlight StoreKit 환경 판정 지연/확인 불가 | fail closed 및 실제 배포 검증 필요 상태 기록 |
| WatchConnectivity reply timeout | 요청 수락/실제 알림 낭독 구분, 자동 중복 발송 없이 원래 ID로 취소 가능 |
| 긴급 entitlement 프로비저닝 | iOS/watchOS capability 설정 및 signed 배포에서 별도 확인 |
| 실제 알림 없는 Siri 낭독 | 이 진단 도구의 검증 목적. OS 사용자 설정을 읽고 수동 증거를 기록 |
| 일반 알림에 영향 | 전용 prefix/category·delegate 분기 및 코드 검증 |

Overall medium. 공개 API와 SDK 컴파일 확인까지 완료했고, TestFlight 실제 설치와 헤드폰 낭독은 기능 자체를 통해 확인해야 한다.

## Implementation Result

- 변경 기능의 단위 테스트 14건과 iPhone UI 5건, iPad 1건, Duo 접힘·펼침 각 1건 통과. 네 기기 상태의 실제 캡처 16장을 보존했다.
- 기기별 한국어 캡처와 남은 시험 조건은 [실제 화면](../design/phone-design-map/actual/testflight-siri-diagnostics-2026-12-19/index.html)에 기록한다.
- 일반 사용자 기능 공지 제외. 물리 TestFlight 설치, Watch의 실제 통신 및 AirPods의 Siri 낭독 관찰은 진단 메뉴로 진행한다.

## 개발 빌드 후속 변경

사용자 요청에 따라 일반 Xcode Debug 빌드에서도 진단 진입 및 실제 알림 서비스를 허용한다. Release의 검증된 TestFlight 조건과 명시적인 Debug simulator fixture 인자는 독립적으로 유지한다. 일반 개발 실행에는 DEBUG 표시를 사용한다.

후속 검증은 전체 기기 대상 Debug 빌드, Debug/Release 공유 코드의 iOS·watchOS SDK 컴파일, 단위 테스트 15건 및 iPhone 일반 Debug·TestFlight fixture UI 2건을 통과했다. 일반 Debug 실제 화면 2장을 디자인맵에 추가했다.
