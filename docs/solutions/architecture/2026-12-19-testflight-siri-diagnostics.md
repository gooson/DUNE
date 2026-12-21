---
tags: [testflight, siri, notifications, watchconnectivity, watchos, diagnostics]
category: architecture
date: 2026-12-19
severity: important
related_files:
  - Shared/SiriNotificationDiagnostics.swift
  - DUNE/Presentation/Settings/SiriDiagnosticsView.swift
  - DUNEWatch/WatchConnectivityManager.swift
  - DUNE/App/AppNotificationCenterDelegate.swift
  - DUNEWatch/WatchPlanNotificationDelegate.swift
related_solutions:
  - docs/solutions/architecture/2026-12-12-watch-running-iphone-headphones.md
---

# Solution: TestFlight Siri 구간 안내 실기기 진단

## Problem

러닝 구간 안내를 OS Siri 알림 읽어주기로 발화시키면서 화면 표시와 알림 센터 기록을 최소화할 수 있는지 실제 iPhone·Watch 및 AirPods 환경에서 확인할 필요가 있다. 로컬 알림 생성 성공이나 앱의 자체 TTS 성공으로는 Siri가 실제로 읽었는지 판정할 수 없다. 운동 기록을 만들지 않고 여러 경우를 반복할 수 있는 도구가 필요했다.

## Solution

- `SettingsView`의 진단 진입과 공유 알림 서비스의 실행을 Debug 빌드 또는 검증된 StoreKit sandbox 앱 거래에 허용한다. Release의 앱스토어 production·확인 불가 상태에서 진입을 닫는다. 일반 Debug 실행은 실제 알림 서비스를 사용하며, 개발 시뮬레이터의 명시적 UI 테스트 인자만 합성 fixture를 사용한다. 실제 TestFlight 설치에서 거래 확인이 되는지 실물 검증이 필요하다.
- `SiriDiagnosticNotificationService`가 `UNUserNotificationCenter`와 연결된 Watch의 즉시 메시지를 사용한다. 일반/긴급, 알림음, 지연, 전경 표시를 선택하고 대상 기기 설정을 조회한다. 일반 앱 알림 처리와 충돌하지 않도록 전용 UUID namespace를 사용한다.
- Watch 요청 전 ID·대상·옵션과 알 수 없는 요청 상태를 로컬에 보존한다. 응답 후 예약 성공 여부와 설정만 갱신하고 사용자가 입력한 관찰을 보존한다. 예약 시각이 지나면 재시험 가능하게 하고 미확정 결과는 취소/정리 경로로 남긴다.
- 정리 요청에서 먼저 보류 대상을 지운 뒤, 보류 ID와 배달 ID의 합집합에서 진단 namespace만 지운다. 일반 건강 알림과 앱 알림함을 건드리지 않는다.
- 결과는 Siri 음성, 화면, 알림 센터, 진동, 별도 알림음의 실제 수동 관찰로 구성하고 20건까지 보존·복사한다. 샘플 메시지는 합성 정보다.

## Prevention

- TestFlight 여부는 `DEBUG`만으로 판단하지 않는다. Release의 verified StoreKit sandbox와 앱 ID를 확인한다. 개발 서명 환경 역시 sandbox일 수 있으며 물리 TestFlight 확인이 최종 증거다.
- 알림 생성 성공, 알림 배달 확인, 사람이 들은 Siri 음성을 분리한다. 전경 표시 옵션은 전경 중인 앱에만 적용된다. 잠금 화면/배너/알림 센터는 사용자의 시스템 설정을 직접 바꿔 시험한다.
- 알림 권한/연결/지원 불가 상태로 잘못된 성공을 표시하지 않고, 즉시 전송의 응답 손실에는 원래 요청 ID를 유지한다. 별도 진동이나 차임 여부는 사용자가 확인한다.
- 변경은 이 진단 기능에 한정했으며 일반 사용자 기능 공지 대상에서 제외한다.

## Lessons Learned

Siri 알림 읽어주기와 화면 출력은 시스템 설정에 의존하고 앱은 Siri 낭독 완료 콜백을 받을 수 없다. 시뮬레이터에서는 UI·요청 상태와 서비스 분기를 확인하며 실제 AirPods 및 배포 기기에서 소리와 화면을 관찰한다.

## Verification

- iPhone과 Watch의 일반 기기 대상 빌드 성공. 진단 공유 서비스의 권한, 예약, 정리, 전경 분기 및 모델을 확인하는 Swift Testing 테스트 14건 성공.
- iPhone UI 테스트 5개 메서드가 모두 통과했다. 초기 UI 테스트의 스크롤 및 UIKit Switch 중심점 터치 실패를 실제 입력 위치와 상세 스크롤 대상으로 수정하고 해당 메서드를 재검증했다.
- iPad 1건, Duo 접힘·펼침 각 1건이 통과해 iPhone을 포함한 8개 실행 경로를 확인했다. Duo의 짧은 화면에서 스크롤하기 전 예약 결과 요소가 생성되지 않은 테스트 문제를 수정했다.
- [기기별 실제 화면과 출처](../../design/phone-design-map/actual/testflight-siri-diagnostics-2026-12-19/index.html)를 보존한다. 시뮬레이터는 실제 Siri 음성, Watch 물리 통신, 서명된 TestFlight 거래를 증명하지 않는다.
- 검토의 P1 0건, P2 11건과 P3 3건은 모두 해결했다. 원격 출시 전에 이번 검증의 대상과 남은 제약을 확인한다.
