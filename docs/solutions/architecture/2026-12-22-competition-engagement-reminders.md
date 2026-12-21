---
tags: [game-center, weekly-league, notifications, user-consent, race-condition, utc, swiftui, xctest]
category: architecture
date: 2026-12-22
severity: important
related_files:
  - DUNE/Presentation/Activity/Competition/CompetitionModel.swift
  - DUNE/Data/Services/CompetitionReminderScheduler.swift
  - DUNE/Presentation/Activity/Competition/CompetitionEngagementCard.swift
  - DUNE/Presentation/Settings/SettingsDetailView.swift
  - DUNETests/CompetitionModelTests.swift
  - DUNEUITests/Full/CompetitionEngagementUITests.swift
related_solutions:
  - docs/solutions/architecture/2026-12-21-game-center-competition-publication.md
---

# 운동 리그의 주간 참여 안내와 알림 동의 보존

## Problem

운동 리그에 접근하려면 Activity 탭의 진입점을 찾아야 했다. 참가자는 주차 시작과 마감 시점을 놓칠 수 있었고, 미참가자에게 시스템 알림을 반복해서 보내면 설정을 강요하는 경험이 된다. 또한 점수 제출 중 알림 설정을 바꾸면 비동기 제출 시작 시 읽은 참가 상태가 늦게 저장되면서 최신 알림 선택을 덮어쓸 수 있었다.

## Solution

| 파일 | 변경 |
| --- | --- |
| CompetitionEngagementCard, DashboardView | 미참가자에게 주간 참여 카드를 표시한다. 닫은 UTC 주차를 저장하고 다음 주에 다시 표시할 수 있다. 참가자의 이번 주 점수와 확인된 순위는 Today에 표시한다. |
| SettingsDetailView, CompetitionConsentView | 설정의 Game Center와 리그 설정에서 같은 계정의 참가 및 알림 선택을 읽고 갱신한다. 기본 알림 선택은 OFF이며 시스템 권한은 명시적 행동 후 요청한다. |
| CompetitionReminderScheduler | UTC 월요일 00:00과 일요일 12:00 반복 알림을 예약한다. 한국에서는 각각 월요일 오전 9시와 일요일 오후 9시다. 참가 철회, 알림 해제, 계정 변경 및 권한 상태를 반영하고 예약·취소 작업을 직렬화한다. |
| CompetitionModel | 제출 완료 후 계정과 세대를 검사한 뒤 최신 참가 상태를 다시 읽고 해당 제출 영수증만 갱신한다. 다른 종목 및 알림 선택을 함께 보존한다. |
| ContentView, NotificationInboxManager | 알림을 탭하면 Activity의 기존 운동 리그 경로로 이동한다. 알림 텍스트에는 개인 점수와 닉네임을 넣지 않는다. |
| WorkoutCompletionSheet | 참가자의 주간 점수 및 현재 확인된 순위 요약을 표시하고 운동 회고·메모 저장 흐름을 유지한다. |

점수가 제출되는 동안 알림을 양방향으로 전환하는 회귀 테스트를 추가했다. 새로운 영수증과 마지막 사용자 선택이 함께 영속화되어야 한다.

## Prevention

- 비동기 외부 쓰기가 끝난 뒤 계정과 요청 세대를 재검증하고 최신 저장값의 변경 대상 필드만 갱신한다. 동의 상태는 별도 동작에서 변경될 수 있다.
- 주차 기준과 알림의 반복 달력 시간대를 UTC로 통일하고, 알림 선택·시스템 권한·참가 상태를 조합해 실제 예약 가능 여부를 확인한다.
- 참여 안내를 닫은 경우 같은 UTC 주차 내 앱 재실행 후에도 닫힘 상태가 유지되는지 검사한다. Fixture 재실행이 사용자의 저장 상태를 다시 초기화하지 않도록 명시적 초기화 인자를 분리한다.
- SwiftUI의 접근성 식별자가 부모에서 자식에 전파되는 경우 버튼 단위 식별과 실제 접근성 트리를 확인한다. Native Switch의 UI 테스트는 스위치 영역을 직접 탭하고 재진입 후 값을 읽어 확인한다.
- Duo와 iPad의 운동 완료 검증은 실제로 표시된 시트의 운동 버튼에서 시작하고 완료 시트의 상태를 확인한다.

## Lessons Learned

로컬 알림은 서버나 개인 순위 데이터 전송 없이 주차 경계 안내를 제공한다. 동의가 해제되면 예약을 취소하고, 시스템 권한이 거부된 경우 실제 상태를 표시한다. 참가 동의와 알림 선택은 각각 영속화하되 경쟁하는 비동기 갱신에서 최신 값을 보존해야 한다.

전용 시뮬레이터의 iPhone 9개, iPad 2개, Duo 접힘 5개, 펼침 5개 UI 경로를 통과했으며 24개 캡처를 [실제 디자인맵](../../design/phone-design-map/actual/competition-engagement-2026-12-22/index.html)에 기록했다. 시뮬레이터 테스트는 격리된 Game Center/운동 fixture를 사용한다. 실제 Game Center 계정과 실물 기기의 알림 수신은 TestFlight 검증 항목이다.

Apple 참고 문서

- [알림 권한 요청](https://developer.apple.com/documentation/usernotifications/asking-permission-to-use-notifications)
- [달력 기반 알림 트리거](https://developer.apple.com/documentation/usernotifications/uncalendarnotificationtrigger)
