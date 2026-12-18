---
tags: [watchos, user-notifications, healthkit, hydration, daily-goals, workout-rewards, swiftui, watch-connectivity, accessibility]
category: architecture
date: 2026-12-18
severity: important
related_files:
  - Shared/CelebrationSnapshot.swift
  - DUNE/Data/HealthKit/DailyGoalNotificationCoordinator.swift
  - DUNE/Data/Persistence/NotificationThrottleStore.swift
  - DUNE/Data/Persistence/PersonalRecordStore.swift
  - DUNE/Data/Services/NotificationServiceImpl.swift
  - DUNEWatch/WatchCelebration.swift
  - DUNEWatch/ContentView.swift
related_solutions:
  - docs/solutions/architecture/2026-12-12-notification-badge-award-snapshot.md
  - docs/solutions/architecture/2026-03-03-workout-reward-system.md
  - docs/solutions/healthkit/2026-03-06-step-detail-header-notification-total-sync.md
---

# Solution: 발송 당시 기록으로 표시하는 Watch 성취 알림

## Problem

기존 알림은 제목과 본문에 표시할 정보가 포함되어 있었으나, Watch에서 발송 당시 실제 수치와 목표, 이전 기록을 복원할 수 있는 공유 계약이 없었다. 걸음 관찰자는 HealthKit의 새로운 샘플 양을 받지만 성취에는 해당 날짜의 누적 값이 필요하다. 수분은 휴대폰에서 확정한 섭취 원장을 사용하고, 중복 후보가 남아 있을 때에는 확정하지 않아야 한다.

같은 목표를 여러 관찰 콜백에서 평가하거나 운동 도중 알림을 탭할 수 있다. 시스템 알림과 앱 성취 공개의 각각의 표시 영역, 이동 시점, 접근성도 고려해야 한다.

## Solution

| 파일 | 변경 |
|---|---|
| `CelebrationSnapshot.swift` | 버전, 사건 ID, 날짜, 종류, 제목, 실제 수치·단위·비교 기준을 함께 전달한다. 값의 범위, 최대 지표 수, 인코딩 크기와 목표 달성 여부를 검증한다. |
| `DailyGoalNotificationCoordinator.swift` | HealthKit의 당일 실제 걸음과 확정 수분을 각각 평가한다. 같은 평가에서 새로 확인된 목표만 묶고, 각 사용자 설정을 보존한다. |
| `IntakeLedger.swift` | 해당 날짜 범위를 반열림 구간으로 확인한다. 미해결 수분 후보·원본 비교가 있으면 결괏값을 보류하고, 정렬 없는 순회로 확정 합계를 계산한다. |
| `NotificationThrottleStore.swift` | 두 목표의 임시 예약을 동일 잠금에서 관리한다. 시스템 제출을 확인한 시점에 기존 당일 throttle 키를 기록하며, 실패한 예약은 해제한다. |
| `NotificationServiceImpl.swift` | 즉시 제출이 실패하면 같은 요청과 알림함 ID로 한 번 재시도한다. 두 번 실패한 목표 알림의 이력을 제거하고 이후 실제 평가를 허용한다. |
| `PersonalRecordStore.swift` | 실제 보상 결과와 mutation에서 읽은 이전 기록을 구조화한다. 기존 대표 이벤트 우선순위를 보존한다. |
| `WatchCelebration.swift`, `ContentView.swift` | `WKNotificationScene`과 시스템 보기 액션으로 펼친 알림과 앱 성취 공개를 연결한다. 이전 상세로 복귀하며 활성 운동과 종료 요약이 우선한다. |
| `NotificationHubView.swift` | 단일 걸음 알림은 기존 지표 상세와 연결하고, 수분 및 묶음 목표는 각 수치가 있는 메시지 상세를 연다. 구조화된 걸음 수가 있으면 이를 지표에 사용한다. |

```swift
guard let reservation = throttle.reserveDailyGoals(candidates, now: now) else { return }
// Build the achievement from confirmed metrics for reservation.goals.
let delivered = await delivery.sendDailyGoal(insight)
throttle.finishDailyGoals(reservation, delivered: delivered)
```

수분 알림의 새로운 설정은 이전 걸음 목표 알림 설정을 최초 한 번 이어받고 이후 독립적으로 저장한다. 기존 알림함의 스냅샷 필드는 선택 사항이며 손상된 스냅샷만 제외한 뒤 기존 route를 복원한다. 지원하지 않는 payload 또는 짧게 보기에서 시스템의 일반 제목·본문을 사용할 수 있다.

## Prevention

- 계획할 때 보상과 수치의 원천을 먼저 확인한다. 번역된 알림 문장을 파싱하거나 Watch의 미확정 값으로 대체하지 않는다.
- 당일 목표 예약과 성공 기록은 같은 잠금 및 기존 throttle 키에 연결한다. 즉시 제출 실패, 두 번째 평가, 중복 호출, trend 병합, 날짜 경계의 회귀를 검증한다.
- Watch 알림 UI의 접근성 계층에서 앱이 제공하는 본문과 Carousel이 제공하는 시스템 액션은 각각 조회한다. 시스템 액션은 CollectionView의 Cell로 노출될 수 있다. 좁은 화면에서 본문 요소 전체를 대상으로 스크롤하면 드래그 범위가 화면 밖까지 이어질 수 있으므로 시스템 알림의 실제 ScrollView를 사용한다.
- 상태와 숫자의 렌더링은 실제 시스템 펼친 알림과 앱 내부 공개를 각각 캡처한다. 테스트가 반환하는 hittable 상태와 현재 화면에 보이는 값은 별도로 확인한다.
- 동작 줄이기에서는 최초 프레임부터 완성된 그림과 값을 보여주며, 장식은 별도로 낭독하지 않는다.

## Lessons Learned

watchOS의 시스템 외곽은 앱이 제어할 수 있는 범위와 다르다. 알림 본문은 어두운 면 위에서 테마 색의 밝기를 직접 보정해야 시스템과 앱 간 기본 색상표 차이에 대응할 수 있다. Watch의 작은 뷰포트와 큰 글씨를 위해 지표를 세로로 배치하고, 목표 및 이전 값과 향상 폭은 아이콘 옆의 좁은 열에서 분리해 전체 너비를 사용한다.

알림 제출의 성공과 앱이 직접 확인한 수신은 서로 다른 증거다. 알림 시각 및 iPhone과 Watch 사이의 미러링은 운영체제와 기기 상태에 의존한다. 제출 완료 직후 프로세스가 종료되면 성공 기록과 시스템 등록을 원자적으로 확정할 수 없는 작은 구간이 남는다. 시스템 알림 센터 및 인앱 공개의 재생을 지원하며, 독립적인 Watch 성취 보관함은 추가 설계 범위다.

## Related design

- [승인된 Astra 시안](../../design/layout-map/watch-celebration-notifications.html)
- [화면 배치와 이벤트 정의](../../design/layout-map/watch-celebration-notifications.md)
- [구현 계획](../../plans/2026-12-18-watch-celebration-notifications.md)

## Verification

| 실행 | 결과 |
|---|---|
| 최종 iOS 단위 선택 테스트 | 106개 통과, `watch-celebration-ios-resolved.log` |
| Watch 단위 선택 테스트 | 3개 통과, `watch-celebration-delivery-unit-retry-watch.log` |
| Watch SE 3 40mm | 8개 통과, `watch-celebration-ui-40-corrected.log` |
| Watch Series 12 46mm | 8개 통과, `watch-celebration-ui-46-corrected.log` |
| Watch 시스템 알림 전환 완료 캡처 | 46mm·40mm 각각 1개 통과, `watch-celebration-capture-46.log`, `watch-celebration-capture-40-crown.log` |
| iPhone 18 Pro·iPad Pro 13형·Duo 접힘·Duo 펼침 | 각각 2개 통과, `watch-celebration-ui-iphone.log`, `watch-celebration-ui-ipad.log`, `watch-celebration-ui-duo-folded.log`, `watch-celebration-ui-duo-unfolded.log` |
| visionOS 타깃 | 최종 빌드 통과, `watch-celebration-vision-final.log` |

실제 화면에는 성공한 실행의 첨부만 사용했다. [갤러리 매니페스트](../../design/phone-design-map/actual/watch-celebration-2026-12-18/manifest.json)는 합성 기록, 테스트 이름, 소스 SHA, 기기, 해시 및 Duo의 활성 디스플레이 전후 결과를 보존한다. 40mm에서는 초기 비교값의 잘림을 수정했고, 시스템 보기 액션이 화면 아래에 있는 경우 실제 시스템 스크롤 영역을 사용해 확인했다. 앱의 현재 코드를 기준으로 핵심 검증 범위를 유지한다.

## 새 기능 공지 후보

- ID `watch-celebration-notifications`, 대상 버전은 다음 공개 빌드 확정 시 등록한다.
- 제목 `손목 위의 성취`. 요약 `걸음·수분 목표와 운동 기록을 달성하면 Apple Watch에서 성취 효과와 실제 수치를 확인할 수 있어요.`
- 시작 경로는 iPhone의 설정 → 알림 → 건강 알림이다. 걸음과 수분 목표 알림을 켜고 수분은 Life에서 목표를 설정한다. 수신한 Watch 알림을 펼친 뒤 스크롤하거나 보기 액션을 누른다. 운동 중에는 기존 운동 화면이 먼저 표시된다.
- [실제 캡처와 원본 출처](../../design/phone-design-map/actual/watch-celebration-2026-12-18/index.html)에서 시스템 알림·상세 스크롤·앱 성취 공개를 연결한다. 이미지 캡션은 `알림을 펼쳐 달성 기록 확인`, `아래로 스크롤해 목표와 실제 값 확인`, `보기로 이동해 효과 다시 재생`이다.
- 지원 기기는 페어링한 Apple Watch이며 미러링과 알림 권한은 시스템 설정에 따른다. 수분 목표가 없거나 집계가 확정되지 않으면 수분 달성 알림을 보류한다. 실제 물리 기기 간 미러링과 공지 카탈로그 등록은 다음 공개 빌드에서 확인할 항목이다.
