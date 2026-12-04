---
tags: [today, calendar, historical-snapshot]
category: plan
topic: Today date navigation
date: 2026-12-05
status: implemented
related_solutions: [2026-10-30-shared-score-history-contract]
---

# Today 날짜 탐색

Today가 선택한 날짜를 소유한다. 제목 옆 달력에서 날짜를 고르면 같은 탭에서 해당 날짜의 저장 컨디션, 수면, 운동을 읽고 오늘로 복귀한다. 기존 오늘의 실시간 요약은 그대로 사용한다.

## 구현과 영향 파일

1. DashboardView와 Today 날짜 선택 시트에 달력, 기록 표시, 오늘 복귀를 연결한다. 월별 범위를 제한해서 조회하고 캘린더에서 취소하면 기존 날짜를 유지한다.
2. HourlyScoreSnapshot과 ExerciseRecord를 선택한 기간으로 조회하고 수면 및 HealthKit 운동 조회를 결합한다. 수면은 기존 기상일 집계를 사용한다. 유효한 0을 보존하고 없는 컨디션과 일부 기록을 함께 표시한다. 스냅샷의 기준 시간과 운동의 실제 시작 시간을 구분한다.
3. 기존 ConditionScoreDetailView와 운동 상세에 원래 기록과 선택일을 전달한다. 기본 진입자의 날짜 정책은 유지한다.
4. 레이아웃 맵과 실제 캡처에 달력, 과거 요약, 일부 기록을 연결한다. 기존 테마의 의미색과 기본 탭 바를 사용한다.

## 검증과 위험

- 합성 기록으로 0, 누락, 다음 날 00시, DST, 기존 상세의 날짜를 검사한다. 달력의 기록 표시와 선택 상태를 구분한다.
- Today에서 날짜 변경, 상세 왕복, 오늘 복귀를 전용 iPhone, iPad, Duo의 영향 화면에서 확인한다. Watch에는 이 루트가 없다.
- 조회 실패와 빈 기록을 구별하고 오래된 비동기 결과가 새 날짜로 노출되지 않게 한다. 주 체크아웃의 기존 변경은 보존한다.
