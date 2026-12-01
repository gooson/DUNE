---
tags: [watchos, swiftui, treadmill, incline, scrollview, hit-testing, dynamic-type]
category: general
date: 2026-12-01
severity: important
related_files:
  - DUNEWatch/Views/Cardio/CardioDistanceMetricsPage.swift
  - Shared/TreadmillInclineViews.swift
  - DUNEWatchUITests/Smoke/WatchWorkoutFlowSmokeTests.swift
related_solutions:
  - docs/solutions/general/2026-03-02-watchos-button-overflow-fix.md
  - docs/solutions/general/2026-11-06-workout-spacing-zones-and-indoor-place.md
---

# Watch 실내 달리기 · 경사도와 심박 존 첫 화면 배치

## Problem

전체 폭 경사도 버튼이 평균 페이스와 심박수 사이에 별도 행을 만들었다. watchOS의 버튼 높이와 스타일 여백 때문에 기본 글씨의 40mm 화면에서 심박 존 막대가 페이지 표시까지 밀렸다. 첫 압축 시도에서는 경사도 버튼의 오른쪽 끝도 잘렸다.

## Solution

| 파일 | 변경 |
| --- | --- |
| CardioDistanceMetricsPage.swift | 거리 제목의 오른쪽에 경사도 버튼을 배치한다. 큰 거리 숫자의 상단·하단 여백을 사용해 숫자 크기를 유지하고, 투명한 터치 영역이 화면의 숫자에 닿지 않게 했다. |
| TreadmillInclineViews.swift | Watch 상단 표현과 44pt 터치 영역을 추가했다. 기존 편집 시트와 적용 동작을 사용한다. |
| WatchWorkoutFlowSmokeTests.swift | 스크롤 전 경사도 버튼과 존 막대의 위치, 숫자 영역을 눌렀을 때의 동작, 경사도 적용과 이력을 검증한다. |

상단 버튼의 제목과 수치는 표준 글씨 범위에서 제한적으로 확대한다. 접근성 글씨에서는 전체 폭 버튼을 쓰는 스크롤 배치로 전환한다. 실내 걷기는 기존 주요 지표 페이지에서 조절하고, 야외 달리기 거리 페이지에는 경사도가 표시되지 않는다.

## Prevention

- 화면 요소의 존재와 첫 화면의 배치를 함께 검증한다. 시스템 페이지 표시 위까지 존 막대를 대조하고 새 PNG에서 실제 픽셀을 확인한다.
- 터치 영역을 늘릴 때 주변 수치의 상단을 누르는 검사와 버튼 표시부를 누르는 검사를 각각 둔다.
- Watch 확인은 Git에 연결된 전용 워크트리에서 시작한다. 기기 종류와 실제 목적지 UUID를 확인한다. 다국어 캡처는 언어, 기본 글씨, 백업 경고 설정을 fixture로 고정한다.

## Lessons Learned

버튼의 시각 영역, 터치 영역과 주변 숫자의 글리프가 서로 다른 높이를 차지한다. 작은 화면에서 행을 합칠 때 세 영역을 확인해야 한다. 테스트 기기에 남아 있던 백업 경고는 첫 화면의 사용 가능 높이를 바꿀 수 있다.

40mm 영어·46mm 한국어의 진행·일시 정지 화면과 결과 출처를 보존했다. 걷기와 야외 달리기도 이번 변경에서 확인했다. 테스트는 전용 시뮬레이터의 기본 글씨 범위다. [실제 화면 네 장](../../design/phone-design-map/actual/watch-incline-compact-2026-12-01/index.html)
