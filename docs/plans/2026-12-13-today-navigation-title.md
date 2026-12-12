---
topic: today-navigation-title
date: 2026-12-13
status: implemented
confidence: high
related_solutions:
  - docs/solutions/performance/2026-10-24-today-scroll-root-cause.md
  - docs/solutions/architecture/2026-12-06-today-brief-selected-day-evidence.md
related_brainstorms: []
---

# Today 내비게이션 제목과 달력 버튼

## 배경과 요구사항

Today만 `.principal`의 날짜 버튼을 제목으로 렌더링하고 `.inline`을 강제한다. [승인 시안](../design/layout-map/today-date-navigation-proposal.html)에 따라 Activity와 Wellness가 쓰는 영어 탭 제목 규칙을 Today에도 적용한다. 기본 위치에서 큰 제목이 왼쪽에 놓이고 스크롤할 때 시스템 동작으로 접힌다. 달력은 상단 선두의 독립 버튼이고 알림·설정은 후미에 둔다. 과거 날짜는 요약 첫 줄과 달력의 접근성 값에서 확인한다.

## 접근 방법

기존 `englishNavigationTitle`과 Activity의 `.topBarLeading` 배치를 재사용한다. [SwiftUI의 선두 배치](https://developer.apple.com/documentation/swiftui/toolbaritemplacement/topbarleading)와 [시스템 큰 제목 동작](https://developer.apple.com/documentation/swiftui/toolbartitledisplaymode/large)을 따르는 구성이다. 탭 루트 스택과 기존 날짜 시트를 유지하고, 선택일 상태·조회·상세 전달은 현재 경로를 사용한다. 본문에 직접 큰 제목을 붙이는 방식은 제목 접힘과 접근성 계층을 별도로 구현해야 하므로 후보에서 제외했다.

## 영향 파일과 구현 단계

| 파일 | 변경 | 검증 |
|---|---|---|
| `DUNE/Presentation/Dashboard/DashboardView.swift` | Today 제목과 단독 달력 버튼, 현재 조회 날짜의 접근성 값 | 앱 빌드, Today와 과거 조회에서 동일한 제목과 달력 확인 |
| `DUNEUITests/Visual/TodayReadingUITests.swift` | 날짜 탐색 테스트에 위치·접근성·선택일 회귀와 캡처 추가 | 오늘, 달력, 과거, 오늘 복귀 결과 확인 |
| `docs/design/layout-map/` | 승인 시안과 T03 내비게이션 계약 연결 | 링크와 시안·구현 표현 일치 확인 |
| `docs/design/phone-design-map/` | T03·T20·T21 진입·상태와 갱신한 실제 화면 기록 | 대상 기기와 캡처 출처 확인 |

## 엣지 케이스와 테스트 전략

- 기록 있는 과거일을 선택하면 제목과 달력 위치가 유지되고, 날짜 요약과 접근성 값이 같은 날을 가리킨다. 오늘로 돌아가면 접근성 값과 본문도 오늘로 복귀한다. 기존 월 이동·선택·시트 취소를 사용한다.
- 첫 화면에서는 달력과 제목이 서로 다른 행에 보인다. 스크롤 시 시스템이 제목을 접고 복귀시 복구하며, 기존 상단 스크롤 회귀 중 관련 선택자를 사용한다. 뷰의 수동 오프셋 보정은 추가하지 않는다.
- 지정된 전용 iPhone·iPad·Duo 접힘/펼침에서 Today 진입, 달력 시트, 과거 보기, 오늘 복귀가 영향 범위다. 워치는 이 화면을 사용하지 않는다. 기기별 실제 캡처와 자동 테스트 결과를 구분해 기록한다.
- 날짜 저장·조회 분기를 추가하지 않아 새 단위 테스트는 필요 없다. 접근성 레이블은 현재 번역을 재사용한다. iPad·Duo 도구가 환경에서 막히면 확인한 단계와 미갱신 화면을 기록한다.

## 위험과 신뢰도

iPad와 Duo에서 시스템 도구 모음의 위치가 다를 수 있다. 기기별 앱 캡처와 접근성 트리에서 독립 버튼, 제목, 선택 날짜가 보이는지 확인한다. 기존 Today 스크롤 문제를 재발시키지 않도록 이미 검증된 루트 ScrollView와 시스템 제목만 사용한다. 구현 신뢰도는 높고 플랫폼별 시각 배치는 실제 실행으로 확인한다.
