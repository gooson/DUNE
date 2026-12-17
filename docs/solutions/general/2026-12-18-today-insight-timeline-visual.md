---
tags: [swiftui, today, insight, timeline, visual-hierarchy, design-map]
category: general
date: 2026-12-18
severity: important
related_files:
  - DUNE/Presentation/Dashboard/Components/TodayDailyBriefView.swift
  - DUNE/Presentation/Dashboard/TodayTimelineView.swift
  - DUNEUITests/Visual/TodayInsightUITests.swift
related_solutions:
  - 2026-12-16-today-insight-snapshot
  - 2026-12-06-today-timeline
---

# 오늘 인사이트와 하루 타임라인의 실제 화면

## 문제

오늘 인사이트와 하루 타임라인의 읽기 순서를 시안에서 실제 화면으로 옮겨야 했다. 인사이트가 기록을 확인한 시각을 기준으로 배경을 정하면, 자정이 지난 뒤 화면을 열어 둔 경우 실제 시간대와 배경이 달라질 수 있다. 타임라인의 로컬 조회가 일부 실패한 경우에는 기록이 없는 하루처럼 보일 수 있었다.

Duo 접힘 검사에서는 타임라인까지 스크롤한 뒤 화면 위쪽의 측정 근거를 다시 찾았다. 아래로만 이동하는 XCTest 도우미의 탐색 방향 때문에 앱에 있는 버튼을 열지 못했다.

## 해결

| 영역 | 변경 |
| --- | --- |
| 오늘 인사이트 | 현재 시간대를 장면에 사용하고, 측정 근거에는 선택한 날짜와 조회 기준 시각을 이어서 표시한다. 수면 비교 막대는 같은 시작점과 척도를 사용한다. |
| 하루 타임라인 | 24시간 시계에서 현재 시각과 기록점을 구분한다. 시간순 기록과 시각 없는 합계·계획을 나누며, 기록 없음은 조회가 완료된 경우에 표시한다. |
| 화면 테스트 | 인사이트에서 측정 근거를 연 뒤 돌아와 타임라인으로 내려간다. 이 순서로 두 카드와 두 상세 화면을 각각 캡처한다. |

## 검증

| 기기 | 선택 검사 | 캡처 |
| --- | --- | --- |
| iPhone 18 Pro | 빈 상태, 기록 상태, 일부 기록 조회 3건 통과 | 9장 |
| iPad Pro 13″ | 빈 상태와 기록 상태 2건 통과 | 9장 |
| iPhone Duo 접힘 · 외부 `LCD` | 빈 상태와 기록 상태 2건 통과 | 9장 |
| iPhone Duo 펼침 · 내부 `LCD-1` | 빈 상태와 기록 상태 2건 통과 | 9장 |

Duo는 XCTest 전후의 활성 패널과 방향, PNG 크기를 대조했다. 수치 힌지 각도는 이 실행에서 읽히지 않았다. 각 캡처의 시나리오·테스트·커밋은 [출처 목록](../../design/phone-design-map/actual/today-visual-insight-timeline-2026-12-18/manifest.json)에 기록했다. 모든 건강 기록과 시각은 합성 자료다.

## 재발 방지

- 조회 기준 시각과 현재 시각을 구분한다. 이력 조회에서는 선택한 날짜의 기준과 기록을 유지한다.
- 조회가 일부 실패한 상태와 정상 조회 후 기록이 없는 상태를 각각 확인한다.
- 좁은 화면에서 위쪽의 상세 버튼과 아래쪽의 카드 사이를 이동할 때 테스트 도우미의 탐색 방향을 확인한다.
- 시안과 실제 화면을 별도로 보존한다. [승인 시안](../../design/layout-map/today-insight-timeline-visual.html) · [실제 화면 디자인맵](../../design/phone-design-map/actual/today-visual-insight-timeline-2026-12-18/index.html)

기존 접근성·테마·시뮬레이터 검증 규칙으로 대응했다. 공지에는 Today에서 **측정 근거**와 **하루 타임라인 보기**를 여는 경로와 갤러리의 실제 캡처를 사용할 수 있다.
