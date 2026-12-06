---
tags: [today, timeline, calendar, healthkit, sleep-sessions, swiftdata, workout-plan, habit-log]
category: architecture
date: 2026-12-06
severity: important
related_files:
  - DUNE/Presentation/Dashboard/TodayTimeline.swift
  - DUNE/Presentation/Dashboard/TodayTimelineSource.swift
  - DUNE/Presentation/Dashboard/TodayTimelineView.swift
related_solutions:
  - docs/solutions/healthkit/2026-12-05-wellness-sleep-source-intervals.md
  - docs/solutions/general/2026-10-25-today-habit-schedule.md
---

# Today 날짜에 실제 시각과 일일 기록을 함께 표시

## Problem

Today 날짜 요약과 훈련 캘린더, Life는 기록 날짜에 서로 다른 필드를 쓴다. 일일 합계의 수정 시각과 수면 구간의 시작 날짜까지 그대로 정렬 키에 사용하면 사용자가 읽는 하루 순서가 달라진다. 같은 운동이 HealthKit과 SwiftData에 저장될 수 있으며 계획의 완료 ID는 실제 운동이 다른 날에 저장돼도 유효하다.

## Solution

- `TodayTimeline`은 날짜를 반열림 구간으로 나눈다. 수면 단계는 기존 30분 간격으로 세션을 구분하고, 각 세션을 종료 날짜의 실제 종료 시각에 배치한다. 공유 스냅샷의 미러 수면은 일일 합계로 읽는다. 미러가 만든 대체 시작·종료 시각은 실제 세션을 나타내지 않는다.
- `WorkoutCalendarActuals.Index`로 HealthKit ID와 완료 ID를 연결한다. 같은 날짜에 원본이 있는 완료 계획은 실제 운동 행에 연결 상태를 붙인다. 연결이 다른 날짜에 있거나 아직 확인되지 않은 경우 선택 날짜의 계획에서 확인한다.
- `HabitLogResolution`에 유효한 값과 0 합계의 제거 표식을 전달한다. 하루 합계는 실제 시작이나 종료 시각을 제공하지 않으므로 시각 없는 목록에 둔다.
- 선택 날짜별로 건강 조회 상태를 보존한다. 오늘과 어제 수면은 공유 Health 스냅샷의 날짜와 입력 상태를 검증한 후 재사용한다. 원본 운동을 열 때 Today의 기존 스택을 사용한다.
- Duo 펼침에서 상단 제목 막대가 복귀할 때 날짜와 운동 행이 58pt 이동했다. 접근성 계층에 기록된 내비게이션 바 높이도 58pt였다.
- 상세에 진입할 때 스크롤의 원래 위치를 저장하고, 복귀할 때 현재 상단 inset을 더해 SwiftUI에 전달한다. 맨 위에서 상세를 연 경우에는 맨 위를 유지하고, 사용자가 새로 스크롤하면 복귀 상태를 해제한다. 수정 후 iPhone과 iPad에서 각각 행 중심 555pt와 687.5pt가 복귀 전후 일치했다.
- Apple 건강 백업 경고는 탭 콘텐츠 앞의 별도 영역에 배치한다. 경고와 설명의 접근성 ID는 각각의 요소에 붙인다. 일반 iPhone·iPad·Duo 펼침에서 경고를 펼친 채 날짜 선택과 과거 타임라인 진입이 통과했다.
- Duo 복구 과정에서 패널 전원을 강제로 전환하자 SpringBoard가 디스플레이 구성 중 종료됐다. 전용 기기의 외부 화면에 앱을 띄운 뒤 힌지만 펼쳐 내부 화면을 활성화했다. 검사 전후 내부 LCD-1, 가로 951×669pt를 확인했다.
- 실제로 목록을 스크롤한 뒤 운동 원본에서 돌아오자 Duo 펼침의 행 중심이 239.3pt에서 유지됐다. [기기별 실제 화면과 이전 실패 진단](../../design/phone-design-map/actual/today-timeline-2026-12-06/index.html)

## Prevention

날짜와 시각을 합치기 전에 저장 값의 뜻을 확인한다. 검증에는 자정을 넘긴 수면, 떨어져 있는 두 수면 세션, 잘못된 대체 합계, 시간을 모르는 기록, 완료 ID 누락과 다른 날짜 완료를 함께 사용한다. 화면 검증에서는 기록이 있는 상태에서 수신 상태가 보이는지, 원본을 열고 돌아올 때 같은 날짜와 위치가 드러나는지 확인한다. Duo 펼침에서는 절대 행 위치에 더해 상단 안전 영역과 제목 막대의 표시 상태를 전후 화면으로 비교한다.

## Lessons Learned

훈련 일정에는 날짜만 저장된다. 일일 합계는 실제 발생 시각보다 나중에 저장될 수 있다. 두 항목 모두 날짜별 탐색에서 읽을 수 있으며 시각순 기록에는 확인된 시각만 사용하는 것이 데이터 계약을 유지한다.
