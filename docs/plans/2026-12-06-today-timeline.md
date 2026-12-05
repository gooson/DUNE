---
topic: today-timeline
date: 2026-12-06
status: approved
confidence: high
related_solutions:
  - docs/solutions/healthkit/2026-12-05-wellness-sleep-source-intervals.md
  - docs/solutions/general/2026-10-25-today-habit-schedule.md
related_brainstorms:
  - docs/brainstorms/2026-02-28-today-tab-enhancement.md
---

# Today 하루 타임라인

## Context

승인된 Bevel Flow Board의 `timeline` 경로를 최신 main
`7f0b9eb3a7e7e4032318f44dd42bcc73778c8233`에서 구현한다. Today 날짜 탐색, 훈련 캘린더, Life 일일 기록의 기존 계약으로 하나의 날짜에 속한 기록을 읽는다.

## Requirements

- Today와 과거 날짜 요약에서 최신 기록 두 건과 다음 일정 한 건을 확인하고 같은 탭에서 하루 기록을 연다.
- 시각이 확인된 기록은 발생 순서로 나열한다. 자정을 넘긴 수면은 종료한 날에 배치하며 시작일을 함께 표시한다.
- 훈련 계획에는 날짜가 저장된다. 현재 데이터 계약에서 해당 일정과 일일 합계는 시각 없는 기록으로 표시한다.
- 완료 ID가 연결된 계획과 실제 운동, 같은 운동의 로컬·건강 기록을 각각 한 번만 읽는다. 이틀에 걸친 연결과 확인할 수 없는 완료 ID는 따로 표시한다.
- 조회 대기, 일부 기록, 건강 데이터 접근 불가, 조회 완료 후 빈 날을 구별한다.
- 원본 상세를 Today 스택에 올리고 시스템 뒤로 가기로 같은 날짜와 스크롤 위치를 복원한다.

## Approach

기존 `DashboardView`에 작은 진입점을 두고 날짜·건강 데이터 허용·새로고침 계약을 전달한다. 새 타임라인에서 동일 시간과 ID를 사용해 SwiftUI의 기존 스택과 스크롤 상태를 유지한다. [Apple NavigationStack](https://developer.apple.com/documentation/swiftui/navigationstack), [Apple ScrollPosition](https://developer.apple.com/documentation/swiftui/scrollposition)

`SleepQueryService`의 수면 단계, `WorkoutCalendarActuals`의 완료 연결과 운동 ID 색인, `HabitLogResolution`의 일일 합계 해결을 재사용한다. 현 타임라인만의 표시 모델을 둔다. 기존 날짜 요약 서비스에 계획과 습관을 결합하는 대안은 달력 월 단위 조회까지 확장하므로 제외한다. 기존 운동 상세를 연결하고, Life와 수면의 당일 기록에는 읽기 전용 상세를 제공한다.

## Affected files and steps

| 단계 | 파일 | 확인할 동작 |
| --- | --- | --- |
| 1 | `docs/design/layout-map/today-timeline.md`, 레이아웃 인덱스 | T03·T21 진입점과 새 상세의 데이터 상태 |
| 2 | `DUNE/Presentation/Dashboard/TodayTimeline*.swift`, `DashboardView.swift` | 날짜 고정, 시각 정렬, 계획 연결, 상세 |
| 3 | 운동 및 습관 공유 계약의 필요한 읽기 진입점, Shared 문자열 카탈로그 | 기존 호출부와 번역 유지 |
| 4 | `DUNETests/TodayTimelineTests.swift`, `DUNEUITests/Visual/TodayTimelineUITests.swift`, 필요한 합성 fixture | 데이터 경계 및 사용자 경로 검증 |
| 5 | 통합 실제 화면 맵과 영향받는 캡처 | 실제 기기 구성·상태와 출처 |

## Edge cases and risks

| 사례 | 처리 |
| --- | --- |
| 수면 시작이 전날 또는 시계 변경일 | 날짜 구간은 Calendar, 시각 정렬은 Date |
| 과거 날짜의 일일 합계를 오늘 입력 | 합계 저장 시각을 실제 발생 시각으로 사용하지 않음 |
| 동일 건강 운동 ID나 완료 ID | 기존 훈련 운동 색인으로 연결하고 실제 운동 후 연결 표시 |
| 파일이나 건강 조회 일부 실패 | 확인된 로컬 자료를 그대로 표시하고 해당 입력의 제한 표시 |
| 다른 작업자가 Today 수정 | 진입점만 수정하고 최신 main 충돌 해결 후 검증 |

## Testing Strategy

- Unit `DUNETests/TodayTimelineTests`. 실제 시각, 수면 자정 경계, 합계와 수정 시각, 계획·완료 연결 및 누락, 다음 일정.
- UI `DUNEUITests/TodayTimelineUITests`. 합성 데이터로 Today·과거 날짜 진입, 짧은 너비와 넓은 너비, 원본 운동 왕복 및 타임라인 위치, 건강 기록 미수신과 계획 표시.
- iPhone, iPad, Duo 접힘·펼침. 영향받는 Today 흐름을 현재 워크트리 전용 기기에서 순차 실행하고 필요한 캡처를 재사용한다. Watch·visionOS는 이 Today 화면을 소비하지 않는다.
- 시뮬레이터마다 지정 실행기의 점유 제한을 적용한다. unit/UI 1,200초, 별도 빌드가 필요하면 900초를 적용한다. 전체 회귀는 요청 범위 밖이다.
- 문자열 카탈로그는 빌드 전후 `swift scripts/format-xcstrings.swift --check --check-manual`로 검사한다.

## Confidence

세 데이터 계약이 분기점에 포함되어 있으며 저장 스키마 변경이 없다. 핵심 실행 위험은 건강 데이터 모의 입력과 iPad·Duo 캡처 환경이다.
