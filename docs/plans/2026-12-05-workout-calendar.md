---
topic: Workout calendar
date: 2026-12-05
status: approved
confidence: high
---
# W15 훈련 캘린더
Activity 주간 계획에서 선택일을 유지하며 월간 탐색으로 전환한다. 계획 상태는 WeeklyWorkoutPlan.Entry, 실적은 저장된 운동과 completedRecordIDs에서 읽는다. 같은 날 운동했다는 이유로 연결하지 않는다.
## 영향 파일과 순서
1. 기존 W15 레이아웃 계약을 확장하고 WeeklyWorkoutPlanView에 주/월 전환, 달력 표식, 날짜별 종목 선택, 준비·완료 상세 및 휴식일 기록을 연결한다.
2. 기존 기록 식별자와 저장 완료 코디네이터를 보존한다. 실제 기록은 저장일과 ID로 분류하고 HealthKit 중복 및 삭제 상태를 고려한다. 기록 없는 날짜에 임의 시각이나 점수를 만들지 않는다.
3. 가상 기록과 W15 XCTest로 한 날짜의 두 세션, 완료된 계획과 별도 운동, 휴식일, 월 이동, iPad 분할 배치를 확인하고 PNG/AX를 실제 맵에 등록한다.
## 검증과 리스크
기존 계획 라우트와 템플릿·루틴 시작 행동을 보존한다. 삭제·다른 날짜에 완료된 기록, 누락된 참조, 월말/연말, 로컬 달력 정렬을 확인한다. 표준 build 900초, targeted unit/UI 1200초, 저장소 잠금 안에서 iPhone과 iPad를 순차 검증한다. 실제 기기 게이트 통과 후 리뷰, 수정, 문서화, Ship한다.
