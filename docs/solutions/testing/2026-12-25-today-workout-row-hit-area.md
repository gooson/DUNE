---
tags: [swiftui, today, workout, hit-testing, accessibility, ui-testing]
category: testing
date: 2026-12-25
severity: major
related_files: [DUNE/Presentation/Dashboard/DashboardView.swift, DUNEUITests/Visual/PeriodHistoryShareUITests.swift, DUNE/App/TestDataSeeder.swift]
related_solutions: [2026-03-14-metric-detail-today-scroll-padding]
---

# Today 운동 행 가운데를 눌러 상세 열기

## 문제

Today의 달리기 행을 눌러도 iPhone과 iPad에서 상세 화면이 열리지 않았다. 행을 상단 바 아래로 완전히 드러낸 뒤에도 같은 결과였다. 상세 화면을 직접 열면 기간 합계가 정상적으로 표시됐다.

## 원인과 수정

운동 행은 제목과 수치 사이에 `Spacer`가 있다. 붉은 호흡의 장식 배경은 터치를 받지 않으며 일반 버튼 스타일에서 이 여백이 터치 영역에서 빠졌다. `DashboardView.metricCard`의 버튼 라벨에 `contentShape(Rectangle())`를 적용해 카드 안의 여백도 탭에 반응하도록 했다. 기존 상세 이동과 날짜별 집계는 그대로 사용한다.

## 재발 방지

`testExercisePeriodTotals`는 실제 Today 버튼을 누르고 달리기 상세 제목과 합계가 표시되는지 확인한다. 테스트용 Today 행과 운동 조회는 같은 달리기 예시에서 날짜와 거리를 가져온다. 카드의 터치 영역을 바꿀 때는 제목이나 숫자에만 탭을 보내지 말고 행 가운데를 눌러 확인한다.

## 검증

iPhone 17, iPad Pro 13형, Duo 접힘·펼침에서 5.0km 행을 열고 30분, 1회, 200kcal, 5.0km를 확인했다. iPhone의 근력 운동 행도 상세 진입을 확인했다. [실제 화면과 출처](../../design/phone-design-map/actual/metric-focus-2026-12-25/index.html)
