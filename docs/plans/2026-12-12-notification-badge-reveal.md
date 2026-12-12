---
topic: notification-badge-reveal
date: 2026-12-12
status: implemented
confidence: high
related_solutions: [2026-03-08-notification-hub-local-push-for-rewards, 2026-03-29-badge-unlock-logic-connection]
related_brainstorms: [2026-03-03-workout-reward-system]
---

# 새 배지 획득 알림에서 전체 화면 메달 공개

## 맥락과 요구사항

승인된 [T11 → T16 시안](../design/layout-map/notification-badge-reveal-t16.md)을 SwiftUI로 구현한다. 알림함에서 신규 배지 알림을 열면 배지 지름이 iPhone 화면 폭의 약 90%까지 커지고 정면으로 회전한 뒤 광택과 물결이 한 번 퍼진다. 운동 종목·배지 종류·획득 당시 기록을 표시한다. 닫기와 다시 보기, 여러 배지 이동, 기존 개인 기록 화면 진입을 지원한다. VoiceOver, 동작 줄이기, 좁은 화면과 큰 글씨를 고려한다.

## 접근

배지 판정 시 추가한 키와 획득 기록을 같은 보상 결과에 담아 알림 라우트의 optional 데이터로 저장한다. PR 기록값은 같은 workout에서 기존 기록 값 추출을 재사용하고 마일스톤은 판정에서 나온 기준을 표시한다. 알림 문구나 최신 최고 기록으로 배지를 추정하는 대안은 번역과 후속 최고 기록 갱신 때문에 사용하지 않는다. 알림당 한 건, 대표 이벤트 우선순위, 로컬 읽음 처리를 유지한다. 시스템 알림은 저장된 항목을 T11 알림함에 전달해 같은 전체 화면을 연다.

## 영향 파일과 구현 단계

| 단계 | 대상 | 변경 및 검증 |
|---|---|---|
| 배지 스냅샷 | `PersonalRecord.swift`, `WorkoutActivityType.swift`, `PersonalRecordStore.swift`, `PersonalRecordService.swift` | 키 추가와 동시에 획득 종류·기록 캡처. 혼합 PR, 재처리, 후속 기록 테스트 |
| 알림 라우트 | `NotificationInboxItem.swift`, `BackgroundNotificationEvaluator.swift` | 선택된 배지 알림에 payload를 추가. Codable round trip, 레거시 디코딩 테스트 |
| UI | `NotificationHubView.swift`, `WorkoutBadgeRevealView.swift`, `Localizable.xcstrings` | 허브가 전체 화면을 열고 닫힌 뒤 T16을 로컬 push. 배지별 시각화·다시 보기·동작 줄이기 |
| 검증 및 디자인맵 | 테스트 seed, Notification UI XCTest, 디자인맵 레이아웃·실제 화면 | 배지 진입/여러 장/닫기/T16 검증과 동일 실행의 실제 PNG 수집 |

## 상태 및 검증

- 식별 정보가 없는 기존 알림은 현재 개인 기록 진입을 유지한다. 새 알림의 배지 목록에 이미 획득한 키는 넣지 않는다.
- 값이 누락되면 배지 종류는 보여 주고 값은 생략한다. 같은 운동에서 마일스톤과 PR 배지를 함께 얻으면 각각 한 장씩 보여 준다.
- 기존 알림 대표가 레벨 상승인 경우 기존 레벨 상승 동작을 유지한다. 시스템 알림 fallback payload에는 건강 기록값을 추가하지 않는다.
- 관련 unit은 WorkoutRewardStoreTests, NotificationInboxStoreTests, EvaluateHealthInsightUseCaseTests, NotificationPresentationPlannerStandaloneTests의 관련 분기를 실행한다. iOS UI는 신규 NotificationBadgeRevealUITests에서 알림함·시스템 응답·여러 배지·레거시·큰 글씨를 확인한다. 시뮬레이터를 탭과 분리된 작업 전용으로 사용한다.
- T11에서 진입하는 T26 배지 공개와 개인 기록 진입을 iPhone 기본 크기와 대표 큰 화면에서 확인하고, 영향받는 iPad와 Duo 접힘·펼침 실제 캡처를 수집한다. 기기·상태별 증거를 확인하기 전에는 머지하지 않는다. Watch의 UI 변경은 없다.
- 주요 위험은 중복 배지와 오래된 알림의 잘못된 수치, cover 닫힘과 push의 경쟁이다. 저장 시점 snapshot과 dismiss 완료 콜백으로 각각 방지한다.

## 실행 결과

iOS 단위 57건, iPhone UI 6건과 iPad UI 1건이 통과했다. T26의 iPhone 기본·동작 줄이기와 iPad 캡처, T16 iPhone 캡처는 [실제 화면](../design/phone-design-map/actual/badge-reveal-2026-12-12/index.html)에 보존했다. Duo의 기존 전용 복제본과 새 전용 기기에서 런타임 데이터 마이그레이션이 실패해 두 자세를 미검증으로 남겼다.
