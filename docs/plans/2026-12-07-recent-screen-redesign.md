---
topic: 최근 추가 화면 12종 SwiftUI 적용
date: 2026-12-07
status: completed
confidence: medium
related_solutions:
  - 2026-12-06-today-brief-selected-day-evidence
  - 2026-12-06-today-timeline
  - 2026-12-05-wellness-sleep-source-intervals
related_brainstorms:
  - 2026-03-29-today-tab-evolution
---

# 최근 추가 화면 12종 SwiftUI 적용 계획

## 맥락과 요구사항

[첨부 화면별 레이아웃 기준](../design/layout-map/recent-screen-redesign.md)과 [조작 시안](../design/theme-map/themes/dune-recent-screen-redesign.html)을 적용한다. 오늘 요약과 측정 근거·시간축, 운동 메뉴·캘린더·최근 운동, 웰니스 요약과 3개 측정 상세, 습관 비교의 설정·결과를 다룬다. [4탭과 항해 테마의 기존 기준](../design/layout-map/maritime-theme-editions.md), 시스템 탭 및 뒤로 가기, 화면별 데이터와 읽기 전용 기록 출처를 따른다. 브라우저 예제값을 앱에 주입하지 않는다.

## 접근

기존 데이터와 탐색 타입 위에서 정보 위계만 바꾼다. 카드와 내비게이션 행에는 기존 HeroCard·StandardCard·CardNavigationHeader를 사용하며 배경은 DetailWaveBackground를 적용한다. 주·월·날짜·측정 상태 등 기존 상태는 같은 모델에서 읽는다. 전체 SwiftUI 재구성은 선택일과 스크롤·탭 위치, 운동 링크 상태 전환 위험이 커 기존 구성과 타입을 재사용한다. 표준 차트로 수면의 0 기준 막대와 HRV·안정시 심박수의 누락일·단위·범위를 표현한다. 날짜와 값은 접근성 텍스트로 제공하고 큰 글씨에는 한 열을 제공한다. [Apple 차트 가이드](https://developer.apple.com/design/human-interface-guidelines/charts) · [SwiftUI 접근성 설명](https://developer.apple.com/documentation/swiftui/accessible-descriptions)

## 영향 파일 및 구현 단계

| 단위 | 파일 | 변경 · 자체 검증 |
|---|---|---|
| 1. Today | TodayDailyBriefView.swift, TodayTimelineView.swift | 수면 비교, 카드·시간축·일일 합계. 선택일에 속한 측정과 운동, 상세 복귀 검증 |
| 2. Activity | WorkoutMenuView.swift, ExerciseListSection.swift, WeeklyWorkoutPlanView.swift, WorkoutCalendarPeriodView.swift | 오늘 계획을 읽는 히어로, 테마 배경, 날짜별 최근 운동, 주·월·선택일과 기록·휴식 상태. 네 가지 진입 및 저장 경로 검증 |
| 3. Wellness | WellnessView.swift, WellnessVitalSourceViews.swift, 수면 예측 카드 | 예측 아래 읽는 세 지표와 상세 그래프의 최신·범위·출처. 기록 없음·오래됨·부분 누락과 비교 범위 표시 |
| 4. Life | HabitComparisonView.swift | 선택 타일, 비교 표본 부족 기준, 준비된 두 평균과 차이. 수면 접근 제한과 원본 날짜 탐색 |
| 5. 검증과 맵 | DUNEUITests/Visual, DUNEUITests/Full/ActivityExerciseRegressionTests.swift, Shared 문자열 카탈로그, 레이아웃·테마·실제 화면 맵 | 새 UI 앵커와 캡처, ko/en/ja 문자열, 기기별 캡처 출처 |

## 경계 조건 및 위험

- 측정 없음·깊은 링크·HealthKit 일부 실패·오래된 최신값을 별도 상태로 읽는다. Today 수면의 14일 평균과 Wellness의 28일 범위를 구분한다. 기준선과 차트 데이터가 비면 추정해서 그리지 않는다.
- 하루 합계에 시각을 채우지 않는다. 타임라인에서 기록을 열어 돌아올 때 날짜와 스크롤 위치를 유지한다.
- 캘린더의 기록과 계획을 같은 날짜에 표시하되 원본 운동의 중복 억제, 여러 세션 선택, 휴식 지정·해제의 기존 보호 경로를 사용한다.
- 비교는 최근 60일에서 두 그룹이 최소 5일씩 유효할 때만 평균을 표시한다. 수면 조회 제한 시 기존 컨디션 선택을 제공하고 인과를 암시하는 문장을 피한다.
- iPhone·iPad·Duo 접힘/펼침의 변경 시안 배치와 실제 화면을 확인한다. Watch 소스와 공유 UI 소비자를 변경하지 않는 범위다. 원화와 값 사이 대비 및 시스템 바 아래의 스크롤을 캡처에서 확인한다.

## 테스트 전략

- 데이터 계약은 기존 테스트와 생성 데이터로 확인한다. 표현만 바뀐 부분은 선택된 XCTest의 새 앵커와 핵심 동선으로 검증한다.
- 기존 TodayBriefUITests, TodayTimelineUITests, WellnessVitalSourceUITests, HabitComparisonUITests와 ActivityExerciseRegressionTests 중 메뉴·캘린더·최근 기록에 맞는 메서드를 선택한다. 정상·누락·표본 부족·휴식 상태에 필요한 새 검증과 캡처를 추가한다.
- 브랜치 실행기는 빌드·UI를 중복 실행하지 않고 전용 기기에서 선택된 테스트와 캡처를 순차 실행한다. 실제 iPhone·iPad·Duo 이미지에서 제목·수치·탭·버튼의 겹침을 확인한다. 실행 조건과 미검증 범위는 실제 화면 맵에 별개로 기록한다.
- 문자열 변경 시 포맷·수동 extraction 상태를 빌드 전후 확인한다. 레이아웃·테마 인덱스 링크와 테마 생성본, parity 검사도 확인한다.

## 확신 평가

중간. 12개 화면의 데이터·탐색 진입과 시안이 확인됐다. 넓은 화면의 차트와 목록, 코어 시뮬레이터 권한과 전용 기기 등록은 Work·UI 단계의 실제 검증으로 확정한다.

## 구현 검증

SwiftUI 적용과 지정 시나리오 확인을 마쳤다. iPhone·iPad·Duo 접힘·펼침에서 12개 화면을 촬영했다. [사용자 경로와 캡처 출처](../design/phone-design-map/actual/recent-screen-redesign-2026-12-07/index.html)와 [재발 방지 기준](../solutions/testing/2026-12-12-recent-screen-visual-contracts.md)을 기록했다.
