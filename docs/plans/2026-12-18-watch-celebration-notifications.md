---
topic: Watch 성취 알림
date: 2026-12-18
status: implemented
confidence: medium
related_solutions:
  - docs/solutions/architecture/2026-12-12-notification-badge-award-snapshot.md
  - docs/solutions/architecture/2026-03-03-workout-reward-system.md
  - docs/solutions/healthkit/2026-03-06-step-detail-header-notification-total-sync.md
related_brainstorms:
  - docs/brainstorms/2026-03-03-workout-reward-system.md
---

# Watch 성취 알림 구현 계획

## Context

사용자가 승인한 [Astra 조작 시안](../design/layout-map/watch-celebration-notifications.html)과 [배치 계약](../design/layout-map/watch-celebration-notifications.md)을 최신 origin/main `cf17e8a52`에 적용한다. 실제 달성 정보와 효과를 Watch의 펼친 알림에 표시하고, 앱에서 다시 볼 수 있게 한다.

## Requirements

- 기존 걸음 및 운동 보상 알림의 대표 이벤트 정책과 수신 경로를 유지한다. 수분 목표 달성과 같은 시점에 새로 확인한 두 목표 묶음을 추가한다.
- 알림 발생 시점의 실제 수치·목표/이전 값·보상 종류를 버전 있는 공유 스냅샷으로 전달한다. 동적 알림에서 약 0.7초 애니메이션, 앱에서 성취 공개와 다시 보기, 정지 프레임(동작 줄이기)을 제공한다.
- 알림 제목과 본문은 기본 표시에서 이해 가능해야 한다. 잘못된 payload는 기본 알림으로 처리하고 이전 iOS 알림 경로를 보존한다. 활성 운동과 종료 요약을 방해하지 않는다.
- 개인 건강 알림과 기존 설정, 개인정보 정책을 존중하며 앱 로그에 값·식별자를 추가 공개하지 않는다.

## Approach

`WKNotificationScene` 및 `WKUserNotificationHostingController`로 기존 iPhone 미러링 카테고리를 확장한다. 시스템이 짧게 보기와 상단/닫기 외곽을 관리하고 앱은 펼친 본문만 렌더링한다. Watch의 알림 탭은 유효한 스냅샷을 보관하고 활성 세션 종료 후 공개한다. Apple [custom long look](https://developer.apple.com/documentation/watchos-apps/customizing-your-long-look-interface), [presentation](https://developer.apple.com/documentation/watchos-apps/presenting-notifications-on-apple-watch), [testing](https://developer.apple.com/documentation/watchos-apps/testing-custom-notification-interfaces)을 참고한다.

| 대안 | 결정 |
|---|---|
| 제목/본문 파싱 | 기록·언어·단위가 바뀌므로 사용하지 않는다. |
| Watch에서 실시간 재조회 | 발생 시점과 현재 값이 다르고 연결 실패가 가능하므로 스냅샷을 사용한다. |
| Watch 별도 중복 로컬 발송 | OS의 미러링과 충돌하므로 iPhone의 확정 알림을 사용한다. |

## Affected Files

| 범위 | 변경 |
|---|---|
| Shared/CelebrationSnapshot.swift, HealthInsight, NotificationInboxItem/Store/Manager, NotificationServiceImpl | 구조화된 전달 및 기존 알림 호환 |
| EvaluateHealthInsightUseCase, PersonalRecordStore, BackgroundNotificationEvaluator | 보상 스냅샷 및 걸음 평가 통합 |
| DailyGoalNotificationCoordinator, IntakeStore, NotificationThrottleStore, NotificationSettingsSection/Hub | 수분의 확정 ledger 기반 평가, 사용자 설정, 당일 원자적 중복 방지 |
| DUNEWatchApp, WatchPlanNotificationDelegate, ContentView, WatchCelebrationView | long look scene, 효과와 지표, 공개/재생/닫기, 세션 보호 |
| project.yml, string catalogs, tests, actual design map | 공유 타깃과 현지화, 핵심 단위 및 Watch UI 검증 |

## Steps

1. 공유 payload, 기존 inbox와 알림 발송 경로, 운동 보상 스냅샷을 구현한다. 기존 route와 배지 획득 스냅샷을 보존한다.
2. 확정된 phone ledger/HealthKit 당일 총계의 목표 평가, 독립 설정과 묶음 claim을 구현한다. Watch의 optimistic 값을 사용하지 않는다. 늦게 올 값을 기다리지 않는다.
3. Watch long look/앱 공개, 애니메이션, 접근성 및 안전한 navigation을 구현한다. 운동 ID 직접 이동은 실제 레코드 매핑이 확인되어야 한다. 시뮬레이터 UI fixture는 DEBUG 전용으로 둔다.
4. Swift 카탈로그 정렬/검사, 프로젝트 생성, 영향받는 iOS와 Watch 핵심 단위/Watch UI를 실행한다. 40/46mm 핵심 공개 상태와 실제 알림 전달 가능 범위를 캡처하고, WN01~04 중 미확인 상태의 이유를 기록한다.

## Edge Cases & Risks

| 경우 | 처리 |
|---|---|
| 날짜 변경·목표 미설정·미수신·중복 후보 | 당일 확인된 유효값만 사용. 불확실하면 해당 항목 생략. |
| 알림 설정 OFF 또는 당일 중복 | 각각 독립 필터 후 원자적으로 새로 발생한 목표만 claim. |
| 미지원 버전/손상/기존 알림 | 이전 기본 알림과 route 유지. |
| 여러 운동 보상 | 기존 대표 우선순위와 당시 실제 awarded 값. |
| active/ended workout | 공개를 대기시키고 기존 화면에서 사용자가 나간 뒤 표시. |
| OS 미러링/알림 딜레이 | watchOS 결정. 실제 시스템 표시와 앱 내부 fixture를 별도 검증. |

## Testing Strategy

- Unit: CelebrationSnapshot codec 및 표기, EvaluateHealthInsightUseCase, BackgroundNotificationEvaluator, PersonalRecordStore, NotificationThrottleStore/Settings/Inbox 및 IntakeLedger 핵심 동작, Watch reveal route.
- Watch UI: 6개 대표 성취 공개와 재생·닫기, active/ended 보호, 큰 글씨/동작 줄이기, 실제 시스템 알림 long look. 핵심 selector 및 캡처만 사용하고 전체 회귀는 요청 범위 밖이다.
- iOS/Watch build: 표준 `scripts/test-unit.sh` 및 `scripts/test-watch-ui.sh` 또는 `scripts/build-ios.sh`/`scripts/build-target.sh`로 해당 타깃 컴파일. 같은 worktree에서 한 실행, build 900초/unit·UI 1200초, 소유 전용 기기 사용. 같은 실패는 원인 변경 후 한 번만 재시도.
- 새 기능 공지 대상. 실제 캡처/동영상 및 사용 경로는 검증 결과와 함께 기록한다.

## Confidence

중간. Apple 공식 long-look API와 현재 DUNE 보상/걸음·섭취 데이터 경로를 확인했다. 시스템 알림의 실제 시뮬레이터 표현과 오프라인 미러링은 기기 확인이 필요하다. Astra 데이터 계획과 Watch 계획 리뷰를 반영했다.

## Implementation evidence

- 40mm·46mm Watch에서 각각 8개 선택 UI 통과. 시스템 알림 등록·표시·보기 동작, 성취 7종, 큰 글씨·동작 줄이기, 스크롤·재생·닫기 및 진행 중 운동 보호를 확인했다.
- iPhone 18 Pro, iPad Pro 13형, Duo 접힘과 펼침에서 목표 설정 독립 변경 및 알림 경로의 각 2개 UI 통과. Duo 활성 디스플레이 LCD·LCD-1과 portrait·landscapeRight를 전후 확인했다.
- 최종 수정 후 영향받는 iOS 핵심 단위 106개와 visionOS 빌드가 통과했다. 5관점 리뷰 및 SwiftUI·Apple UX·앱 품질 리뷰와 실제 UI 검증에서 발견한 P2를 수정했다. 최종 PR 코드 재검토에서 P1/P2 잔존 없음. Watch 시스템 알림의 전환 완료 프레임을 촬영한 별도 선택 테스트도 40mm·46mm 각 1개 통과했다.
- [실제 화면 갤러리](../design/phone-design-map/actual/watch-celebration-2026-12-18/index.html)와 [해결책](../solutions/architecture/2026-12-18-watch-celebration-notifications.md)에 원본 출처, 처리 정책 및 미확인 범위를 기록했다.
