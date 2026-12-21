---
tags: [settings, testflight, watchos, notifications, siri, design]
date: 2026-12-19
status: implemented
---

# TestFlight · Siri 구간 낭독 진단

[조작형 시안](testflight-siri-diagnostics.html) · [기존 설정 허브](settings-hub/index.html) · [기존 설정 실제 캡처](../phone-design-map/actual/settings-hub-2026-11-21/index.html)

## 배치와 실행

- S01의 앱 정보 아래에 `진단` 행을 둔다. Xcode Debug 빌드와 검증된 TestFlight 설치 환경에서 노출한다. 진단 화면과 알림 서비스도 같은 조건을 확인한다. Debug 빌드에는 DEBUG 표시를, TestFlight 설치본에는 TestFlight 표시를 사용한다. Release에서 설치 환경을 확인할 수 없거나 production이면 진입을 닫는다. 명시적인 개발 시뮬레이터 UI 테스트 인자만 합성 fixture를 사용한다.
- StoreKit의 검증된 `AppTransaction.environment`가 Sandbox인 경우를 TestFlight 설치 판정의 근거로 조사한다. 개발 환경과 TestFlight의 샌드박스가 겹칠 수 있으므로 실제 TestFlight 설치본과 App Store 설치본에서 환경을 검증한다. `DEBUG` 플래그만으로 배포 설치 여부를 판단하지 않는다.
- `Diagnostics`는 기존 상세 Form의 테마·여백·내비게이션을 따른다. iPad와 넓은 Duo 화면에서는 설정 허브의 상세 열에서 동일한 조작 순서를 유지한다. 사용자 환경의 큰 글씨에서 값과 버튼을 세로로 재배치한다.
- iPhone/Apple Watch 중 하나를 선택해 해당 기기의 로컬 알림을 딱 한 번 예약한다. Watch 요청은 연결·수신 응답이 확인된 경우에만 예약 성공으로 표시한다. Watch의 알림 허용과 Siri 낭독 상태는 Watch에서 조회한 값이다. 연결이 끊겼거나 설정을 지원하지 않으면 실제 상태를 조회할 수 없다고 표시한다.
- 예시 알림은 `구간 안내 테스트` / `3km 통과. 직전 1km 5분 12초.`로 구성한다. 실제 건강·운동 기록은 사용하거나 생성하지 않는다.
- 일반(.active) / 긴급(.timeSensitive), 알림음 유무, 즉시 / 10초 / 20초 지연, 앱 전경 표시(.banner/.list/.sound, .sound, [])를 선택할 수 있다. 긴급 수준은 해당 capability와 사용자 설정을 확인하고 구간 안내처럼 시간에 민감한 테스트에만 적용한다. 앱 전경 옵션은 해당 앱이 실제 전경일 때만 적용된다.
- 알림의 화면 표시 설정은 시스템 설정에서 사용자가 조절한다. `authorizationStatus`, `announcementSetting`, `lockScreenSetting`, `notificationCenterSetting`, `alertStyle`, `soundSetting`, `timeSensitiveSetting`을 가능한 범위만 읽어 오고 설정 복귀 시 갱신한다. Watch의 미지원 항목이나 조회 실패를 꺼짐으로 표시하지 않는다.
- 한 테스트가 예약되어 있는 동안 다시 보내기를 막고 예약 취소가 가능하다. 진단 알림을 일반 DUNE 알림이나 알림함에 기록하지 않는다. 테스트 알림 ID로만 보류·배달된 항목을 정리한다. 일반 건강·운동 알림에는 영향을 주지 않는다.
- 알림 예약 성공, 예정 시각 경과, 배달된 알림 조회는 Siri 발화 성공을 입증하지 못한다. 사용자가 직접 Siri 음성, 화면 표시, 알림 센터, 진동과 별도 알림음을 각각 확인해 기록하고 각 테스트의 옵션·관찰 결과를 로컬에 보관하거나 복사할 수 있다.

## 실기기 검증 기준

| 조건 | 관찰 |
|---|---|
| iPhone 잠금, AirPods 착용, iPhone 음악 재생, 화면 표시 끔, Siri 읽어주기 켬 | Siri가 읽는지, 음량 복원, 화면 표시, 진동 및 알림 센터 기록 |
| iPhone 및 Watch에서 같은 설정, 각 기기에서 알림 발생 | 어느 기기와 헤드폰에서 읽는지 |
| 일반/긴급, 알림음 유무 | Siri 읽기 조건과 시스템 알림음 |
| 전경 표시 정상/소리만/없음 | Watch 또는 iPhone 전경에서 사용자에게 실제 나타난 상태 |
| Siri 읽어주기 끔, 알림 권한 거부, Watch 연결 끊김 | 상태 표시 및 예약 거절·대조 결과 |
| 연속 예약·취소·정리 및 기존 앱 알림 | 지연된 낭독과 중복 여부, 테스트 외 알림의 보존 |
| Xcode Debug 빌드, App Store 설치본, TestFlight 설치본 | 진단 노출 및 실행 경로 |

## 자료 구분

현재 HTML은 로컬에서 상호작용하는 배치 시안이다. 시스템 설정과 예약·낭독의 실제 시뮬레이션은 이루어지지 않는다. [실제 화면과 기기별 검증 상태](../phone-design-map/actual/testflight-siri-diagnostics-2026-12-19/index.html)에 S01 및 S12의 iPhone·iPad·Duo 접힘·펼침 실제 캡처 16장과 일반 Debug iPhone의 진단 진입·알림 설정 캡처 2장을 등록했다.

- [Apple 알림 표시 설정](https://support.apple.com/guide/iphone/change-notification-settings-iph7c3d96bab/ios)
- [Apple 알림 읽어주기](https://support.apple.com/ko-kr/102536)
- [Apple 전경 표시 옵션](https://developer.apple.com/documentation/usernotifications/unnotificationpresentationoptions)
- [Apple StoreKit 설치 환경](https://developer.apple.com/documentation/storekit/apptransaction/environment)
