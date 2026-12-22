---
topic: briefing-archive-checkin
date: 2026-12-23
status: implemented
confidence: medium
related_solutions: [2026-12-06-today-brief-selected-day-evidence, 2026-11-02-morning-briefing-native-layout-and-compact-toolbar, 2026-09-27-habit-reminder-delivery]
related_brainstorms: [2026-03-14-morning-briefing]
---

# 브리핑 보관과 체크인

## Context

사용자가 승인한 iPhone 시안은 Today의 측정 인사이트와 아침 브리핑을 유지하고, 인사이트 다음에 지난 브리핑과 체크인 행을 추가한다. 현재 `MorningBriefingViewModel`은 표시 날짜만 저장하고 `TodayDailyBriefView`는 선택일 HealthKit 원본을 다시 조회한다. 보관된 과거 브리핑과 새 회고 데이터가 필요하다. 현재 iPhone 시안의 검증은 기기 전환 요청에 따라 전용 iPhone 시뮬레이터에서, 실기기는 iPad에서 수행한다.

## Requirements

- 사용자가 그날 처음 실제로 연 아침 브리핑의 생성 시각, 선택일, 고정 원문·측정값과 가능한 출처를 보관한다. 원문 재생성 또는 뒤늦은 표본에 의한 덮어쓰기는 하지 않는다. 과거 자료가 없는 날과 조회 실패는 구분한다.
- Today에서 날짜별 이력을 열고 상세의 작성 당시와 현재 원본을 비교한다. 수정·미수신·추가 수신·조회 실패는 실제 조회 결과를 기준으로 표시한다. 선택 날짜를 유지한다.
- 체크인 설정은 매일/매주 요일과 시각, 켜기/끄기, 취소/저장, 실제 알림 예약 가능 여부를 표시하며 별도 로컬 알림을 등록하고 해당 화면으로 연다. 기존 DailyDigestScheduler와 Life 알림을 유지한다.
- 오늘 운동 및 생활 기록을 읽기 전용으로 보여 주고 날짜별 완료·건너뜀 및 선택적 회고만 저장한다. 저장 실패를 표시하고 취소 시 기존 값을 유지한다.
- 기존 네이티브 Today 테마, 44pt 타깃, 한 열과 상세 최대 폭, 지역화(en/ko/ja)를 적용한다. iPhone·iPad 화면 지원.

## Approach

`IntakeStore`와 같은 보호된 Application Support 파일에 버전 명시 Codable 상태를 원자적으로 저장한다. 독립 보관/체크인 stores는 main actor 관찰 가능한 상태와 실패 시 기존 데이터 보존을 제공한다. 새 CloudKit 모델은 제품 요구에 없으므로 스키마 변경과 개인 건강 자료의 추가 전송을 피한다. 백업/동기화는 기존 로컬 파일 정책과 동일하게 처리하며 이 작업의 보관은 이 기기에서 시작한다. 기존 `BriefingTemplateEngine`의 출력 전체를 저장하고 `VitalSourceLoader`의 선택일 날짜를 사용한다. 당시 표시값이 출처 조회에 일치할 때만 정확한 시각/출처라고 연결하며 불일치는 명시한다. 날짜 키는 기존 현지 날짜 계약을 따른다. 체크인 알림은 `UNCalendarNotificationTrigger`와 pending request 조회를 사용하는 전용 스케줄러를 사용하며 기존 notification route를 확장한다.

| Alternative | Decision |
|---|---|
| 선택일 현재 데이터로 브리핑 재생성 | 과거 원문 보존을 만족하지 못해 제외 |
| SwiftData/CloudKit 신규 모델 | 사용자가 기기 간 전송을 요청하지 않았고 스키마 변경이 불필요하므로 로컬 보호 파일 우선 |
| 기존 21시 요약/습관 알림 재사용 | 다른 사용자 동작과 예약 ID이므로 별도 예약 |

## Affected Files & Implementation

| Files | Step |
|---|---|
| `DUNE/Domain/UseCases/BriefingTemplateEngine.swift`, 신규 브리핑 snapshot model/store, `MorningBriefingView.swift`, 신규 보관/비교 View | 원문·근거·날짜 기록, 원자적 저장, 시간과 현재 기록 비교, 기존 아침 시트 진입점 |
| 신규 check-in model/store/scheduler 및 View, `NotificationInboxItem.swift`, `NotificationInboxManager.swift`, `ContentView.swift`, `DUNEApp.swift` | 회고 저장, 일정·권한·반복/끄기 알림, 체크인 알림 라우팅, 읽기전용 운동/생활 기록 |
| `DashboardView.swift`, `TodayHistoryView.swift`, `TodayBriefCard`(필요시), `Shared/Resources/Localizable.xcstrings` | Today 링크·선택 날짜·빈 상태와 문자열, 기존 항목 유지 |
| `DUNETests` 및 `DUNEUITests` | store readback/relaunch, 날짜 경계, 원본 변화, 예약·실패/권한, 반복/취소/저장/편집/건너뜀, 각 적용된 조작 |
| `docs/design/layout-map`, actual map, solution, release draft | 승인 시안 배치 계약, 실제 캡처 출처와 검증 결과, 공지 대상 기록 |

## Edges / Risks

- 최초 설치·보관 시작 전·부분 기록·HealthKit 권한 없는 경우·조회 실패·타임존 및 자정 경계: 보관본 또는 읽기 실패 상태를 확인하고 기존 파일을 덮어쓰지 않는다.
- 알림 권한 철회·시간 변경·완료/건너뜀 뒤 예정: 실제 pending notification 조회와 설정을 비교하며 빠른 연속 저장의 최종 요청이 남게 한다.
- 화면 뒤로 가기·취소·저장 실패·앱 재실행에서 이전 값과 현재 값이 일치하는지 확인한다. 이전 생산 DB/알림·사용자 기기 기록은 격리 QA 앱에서 테스트한다.

## Testing / Acceptance

- 정확한 unit selector: 새 보관/체크인 store·스케줄 정책, existing BriefingTemplateEngine, notification routing 변경 범위. 기록 보존, 비교 날짜, 실패, 재열기.
- 대상 XCTest 분리: Today → 새 보관 시작/보관 상세/측정 비교 → 뒤로, 체크인 설정 매일/매주/요일/시간/끄기/취소/저장 → 예정 확인, 수행 → 완료/수정/건너뜀 → 다시 열기/저장 readback, 권한/빈 상태. 합성 fixture와 운영 entry point 사용. iPhone 18 Pro Max 소유 시뮬레이터 및 승인된 물리 iPad 격리 앱 검증, 기타 영향 기기 디자인맵 캡처 가능한 범위 명시.
- 실제 캡처와 선택된 테스트 결과가 있어야 merge. 앱 빌드/selector 통과는 실제 화면 검증을 대체하지 않는다.
- 새 기능 공지 대상: 실제 Today→보관함→체크인 흐름 캡처를 준비하고 변경 설명을 릴리스 기록에 남긴다.
