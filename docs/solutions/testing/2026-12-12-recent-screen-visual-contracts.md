---
tags: [swiftui, charts, hit-testing, design-map, dynamic-type, data-provenance, xcuitest]
category: testing
date: 2026-12-12
severity: important
related_files:
  - DUNE/Presentation/Activity/WorkoutMenuView.swift
  - DUNE/Presentation/Wellness/WellnessVitalSourceViews.swift
  - DUNE/Presentation/Dashboard/Components/TodayDailyBriefView.swift
related_solutions:
  - 2026-12-06-today-brief-selected-day-evidence
  - 2026-12-05-wellness-sleep-source-intervals
---

# 신규 화면의 터치 영역과 측정 출처를 실제 기기 배치에서 확인

## 문제

신규 상세에서 핵심 수치와 조작이 여러 표면에 흩어졌다. 태블릿에서는 운동 메뉴의 링크가 접근성 트리에 있었지만 카드 중앙의 빈 영역을 눌러도 반응이 없었다. Wellness에서는 차트 컨테이너의 접근성 식별자가 날짜 버튼에 상속됐고 날짜 영역의 실제 높이가 글자 높이로 줄었다. Today는 과거 날짜의 수면 값을 별도 요소에 표시하면서 출처 링크의 접근성 값에서 측정값을 잃었다.

## 해결

| 화면 | 적용 |
|---|---|
| Activity | 운동 메뉴의 NavigationLink 라벨이 카드 전체를 터치 영역으로 사용한다. 날짜별 최근 운동은 전용 화면에서만 적용하며 날짜 제목에 연도를 표시한다. |
| Wellness | 차트 요소의 식별자와 요일 버튼을 각각 지정한다. 선택한 날짜의 상태를 텍스트와 접근성 선택 속성으로 표시한다. 측정이 없는 날을 차트와 날짜 목록에 남긴다. |
| Today | 선택일의 수면 값을 출처 링크의 접근성 값으로 연결한다. 원본 기록을 열었다 돌아오면 출처 화면에서 같은 날짜를 확인할 수 있다. |
| Life | 최근 60일 두 표본군의 수를 먼저 읽을 수 있다. 두 군이 각각 5일을 충족하면 관측된 평균과 차이, 비교 날짜를 연다. |

## 재발 방지

- 구현 전에 화면 ID, 핵심 수치와 단위, 선택 상태와 다음 행동을 레이아웃 맵에서 확인한다. 기록 없음·일부 누락·표본 부족처럼 결과 영역이 달라지는 상태도 시안에 포함한다.
- 접근성 스냅샷의 식별자와 실제 터치 동작을 각각 검사한다. 넓은 카드의 중앙을 누르고 설정된 경로가 열리는지 확인한다. 차트 날짜 버튼은 비선택 상태에서도 44pt의 터치 높이를 검사한다.
- 테스트에서 기기의 실제 화면에 있는 뒤로 버튼과 시스템 확인을 사용한다. Duo 접힘·펼침은 활성 디스플레이의 전후 확인과 시뮬레이터 원본으로 검증한다.
- 화면이 바뀌면 관련 캡처를 실제 화면 디자인맵에 등록한다. 공개 저장소에 올리는 시안과 촬영에는 독립적으로 만든 합성 기록을 사용한다. 이미지와 영상도 커밋 전에 같은 기준으로 확인한다.

## 확인 기록

[레이아웃과 검수 기준](../../design/layout-map/recent-screen-redesign.md) · [실제 화면과 테스트 출처](../../design/phone-design-map/actual/recent-screen-redesign-2026-12-07/index.html)

## 이번 검증에서 확인한 점

카드의 시각적 폭과 접근성 프레임이 넓어도 빈 영역에서 실제 터치가 전달된다는 뜻은 아니다. 태블릿의 중앙 터치 회귀가 이 차이를 드러냈다. 앱 캡처에서 가로 화면이 잘렸을 때는 디스플레이 전체의 첨부를 사용했고, Duo는 접힘과 펼침의 활성 패널을 따로 확인했다.
