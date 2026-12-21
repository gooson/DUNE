---
topic: 운동 리그 참여와 주간 알림
date: 2026-12-21
status: implemented
confidence: high
related_solutions:
  - docs/solutions/architecture/2026-12-21-game-center-competition-publication.md
  - docs/solutions/architecture/2026-03-08-notification-navigation-request-delivery-dedup.md
---
# 운동 리그 참여 및 주간 알림

## Context
Game Center 운동 리그의 Activity 진입점을 찾기 어렵다. Today, 설정 및 운동 완료에서 자연스럽게 발견하고, 참가자만 명시적으로 주간 알림에 동의할 수 있어야 한다.

## Requirements
- 미참가자의 Today에 현재 주 리그를 소개하는 참여 카드. 닫으면 해당 UTC 주차에는 다시 표시하지 않는다. 시스템 알림 및 Game Center 인증은 사용자 행동 후에만 시작한다.
- 참여자는 Today와 운동 완료 화면에서 확인된 현재 주 점수 및 순위, 갱신/기록 부족 상태를 확인한다. Today 카드에서 기존 리그 화면으로 이동한다. 운동 완료에서는 반영 중인 기록과 기존 메모·회고 저장을 방해하지 않도록 순위 요약을 직접 표시한다.
- Settings 메뉴와 리그 설정 양쪽에서 Game Center 연결/참가 및 주간 알림 설정에 접근한다. 알림 기본값 OFF, 참가·명시적 알림 설정·시스템 권한을 모두 충족해야 예약한다. 참가 철회·계정 변경·알림 OFF 때 즉시 취소한다.
- 정규 주차 시작 월요일 UTC 00:00(한국 오전 9시), 마감 12시간 전 일요일 UTC 12:00(한국 저녁 9시). 월요일 한 번에 지난주 결과 확인과 새 주 시작을 안내한다. 알림의 제목·본문에 점수나 닉네임을 넣지 않는다. 탭하면 운동 리그로 이동한다.
- 제출/공유 동의와 알림 선택을 분리한다. 알림은 계정별 취소 및 앱 수명주기를 반영한다.

## Approach
기존 CompetitionModel, CompetitionEntryCard, Activity navigation, UNUserNotificationCenter 로컬 예약, 알림 inbox route를 재사용한다. UTC 반복 알림은 별도 서버가 필요 없다. 미참여자에게 OS 알림을 발송하는 설계는 사용하지 않는다. 실제 순위가 확인되기 전에는 확인 중/기록 없음 상태를 표시한다.

## Affected files / implementation
| Step | Affected files | Verification |
|---|---|---|
| 1 | Competition reminder scheduler, CompetitionModel, App lifecycle, NotificationRoute, NotificationInboxManager, ContentView | Unit tests for opt-in, cancel, UTC trigger, route |
| 2 | Competition entry/settings/consent, SettingsHubRoute/Home/Search, Today Dashboard | Current week card, dismiss persisted, connect route, opt-in toggle persisted |
| 3 | WorkoutCompletionSheet, shared competition summary | Participating workout completion, verified score/rank and pending state |
| 4 | Shared localization catalog, layout/actual design maps, release note | ko/en/ja format check and actual captures |

## Testing strategy
Run targeted scheduler/model/navigation and dismissal-policy unit classes; UI selectors for Today discovery/dismiss/relaunch, settings connection + opt-in/off, workout completion summary. Use separate worktree-owned iPhone and iPad/Duo profiles where layouts are impacted. No Watch UI change. Reuse compiled evidence and run only failing selectors after a causal change. Inspect actual captures and accessibility IDs. Build timeout 900s, targeted UI/unit 1200s per invocation. Real Game Center account and physical OS notification delivery require live account/device test; local scheduling/route can be verified with fixtures.

## Risks / Edge cases
- UTC boundary and traveling timezone: calculate from CompetitionWeek, same global week boundary.
- Revocation or account change while requesting permission: revalidate before scheduling and cancel pending requests on change.
- Missing/denied permission: keep actual delivery state visible and let user open iOS settings explicitly.
- Existing share consent migration: notification default OFF; no implicit Game Center authentication.
- Delayed sync: do not claim score increase or rank when unpublished or wrong-week.
- User dismisses prompt: persists UTC week, no repeated prompt within same week, settings entry remains available.
- Presentation from Today, Settings, notification and workout result must preserve root navigation ownership.

## Release announcement
Eligible. Show Today entry and Game Center settings with actual screenshots and simple setup steps after validation.
