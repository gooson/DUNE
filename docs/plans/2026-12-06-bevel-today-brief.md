---
topic: Today 브리핑과 예정 운동
category: plan
tags: [today, readiness, workout-plan, healthkit]
date: 2026-12-06
status: implemented
confidence: high
related_solutions: [2026-12-05-workout-calendar]
related_brainstorms: []
---

# Today 브리핑과 예정 운동

## 요구와 설계

승인 보드의 brief 경로를 Today 컨디션 다음에 배치한다. 선택한 날짜의 수면과 바이탈을 요약하고 같은 탭의 측정 근거에서 값, 측정 시각과 출처를 확인한다. 예정 운동은 실제 날짜별 계획을 읽고 같은 탭에서 처방과 저장된 준비도를 보여준다. 계획 저장 모델에 시작 시각이 없으므로 시안의 예시 시각을 표시하지 않는다.

## 영향 파일

| 경로 | 변경 |
|---|---|
| DUNE/Presentation/Dashboard | Today 브리핑, 날짜 선택의 과거 요약, 같은 탭 상세 |
| DUNE/Domain/Models/TodayBriefEvidence.swift | 실측과 날짜 경계, 14일 수면 비교, 저장 준비도 검증 |
| DUNE/Presentation/Exercise/WorkoutCalendarEntryRow.swift | 공용 운동 처방 렌더링 |
| DUNETests · DUNEUITests | 날짜 경계와 브리핑, 저장 템플릿 실제 탐색 |
| docs/design/phone-design-map/actual/today-brief-2026-12-06 | 네 기기 구성의 새 실제 화면과 테스트 출처 |

## 구현 단계

1. DashboardView와 TodayHistoryView에서 #1095의 선택 날짜를 브리핑에 전달한다. 두 화면에서 동일한 날짜 경계를 사용한다. 기존 아침 브리핑 리포트 진입과 자동 표시 설정을 유지한다.
2. TodayBriefEvidence는 #1104의 채택된 일별 측정 소스를 사용한다. 수면은 이전 14일의 측정일만 평균에 넣고 표본 수를 표시한다. 해당일 HRV가 아직 없으면 수면과 안정시 심박은 계속 보여준다. 실패·빈 기록·다른 날짜의 측정은 각각 구분한다.
3. Today 예정 운동은 #1105의 WeeklyWorkoutPlanStore와 달력 처방 뷰를 사용한다. 저장한 동일 날짜의 HourlyScoreSnapshot 준비도를 기준 시각과 함께 표시한다. 휴식·완료·삭제·빈 계획을 구분하고 날짜간 점수 대체는 금지한다. 운동을 시작하거나 계획을 바꾸는 동작은 기존 Activity 메뉴에 둔다.
4. T03·T21과 새 T22·T23의 레이아웃 맵과 실제 디자인맵을 갱신한다. 합성 데이터는 DUNEUITests와 DEBUG fixture에만 둔다.

## 검증

TodayBriefEvidenceTests에서 선택일 경계, 동일 날짜 중복, 이전 14일, 부분 누락과 신뢰 가능한 저장 준비도를 확인한다. TodayBriefUITests에서 실제 계획·측정 출처 열기·뒤로가기, 과거 날짜의 계획과 점수, HRV 누락·빈 계획을 검사하고 T03·T21·T22·T23을 수집한다. 대상은 iPhone·iPad·Duo 접힘·펼침이며 Watch는 이 화면을 사용하지 않는다. 기존 Activity 운동 메뉴와 T09 아침 브리핑의 진입도 유지 여부를 확인한다. 표준 실행기와 소유 기기를 사용하고, 단위·UI는 각 1200초 안에서 직렬로 실행한다.

## 위험

UTC 일자 문자열을 사용해 현재 날짜를 추정하지 않는다. 과거일은 다음날 00시 이전, 오늘은 현재 시각까지 측정을 허용한다. 느린 이전 조회 응답은 새 날짜의 데이터로 반영하지 않는다. 준비도는 읽기 전용 스냅샷이므로 자체 점수 산식이나 운동 조정을 도입하지 않는다.

## 실행 결과

선택 단위 14건이 통과했다. 조회 범위 수정 후 iPhone 3건, iPad와 Duo 접힘·펼침 각 2건이 통과했다. 기존 오늘 날짜 탐색, 아침 브리핑 닫기와 훈련 캘린더도 관련 회귀에서 확인했다. 최종 캡처 원본과 접근성 트리는 [실제 화면 갤러리](../design/phone-design-map/actual/today-brief-2026-12-06/index.html)에 보존했다. 두 번의 Duo 준비 실패는 각각 셸 작업 경로와 활성 표시 포트의 해상도 확인으로 해결했다.
