---
topic: workout-health-access
date: 2026-12-12
status: approved
confidence: high
related_solutions:
  - ../solutions/architecture/2026-03-11-launch-permission-deferral-stability.md
related_brainstorms:
  - ../brainstorms/2026-03-02-watch-workout-start-freeze.md
---

# 첫 운동과 운동 준비도의 Apple 건강 접근

## 요구 사항

- 앱 실행 중 HealthKit 권한 화면을 자동으로 표시하지 않는다. 알림은 기존 정책을 사용한다.
- iPhone·iPad에서는 권한 요청을 완료한 적이 없을 때 운동 시작 직전에 연결을 선택할 수 있다. 시스템 권한 화면에서 돌아온 뒤 시작을 선택한다. 연결 없이 시작할 수 있으며 시작할 때까지 세션을 만들지 않는다.
- 첫 운동에서 연결을 건너뛰면 운동 시작 안내를 다시 띄우지 않는다. 활동 탭에서는 나중에도 사용자가 연결을 선택할 수 있다.
- Watch에서 직접 시작할 때 운동 저장 권한은 Watch가 확인한다. iPhone 준비도에 필요한 읽기 접근은 활동 탭에서 연결할 수 있다.
- 준비도 카드에 심박변이도와 안정 시 심박수의 유효 기록 일수, 최근 수면 1회, 운동 기록 요건을 보여준다. 조회 실패와 기록 부족을 구별한다.

## 영향 파일 및 단계

| 단계 | 파일 | 검증 |
|---|---|---|
| Apple 건강 요청 분리 | DUNEApp, HealthKitManager, 공통 운동 시작 접근 화면 | 새 설치, 기존 요청 완료, 닫기, 거부, 실패 후 재시도, 동시 요청 |
| 운동 시작 연결 | ExerciseStartView, CardioStartSheet, TemplateWorkoutContainerView, ExerciseView | 근력·유산소·템플릿·복합 운동에서 세션 진입 전에 검사 |
| 준비도 상태 | CalculateTrainingReadinessUseCase, ActivityViewModel, ActivityView, 공유 문자열 | 날짜별 유효 심박 기록, 유효 수면, 낡은 심박, 운동 기록, 부분 조회 |
| 실제 화면 | 운동 시작과 활동 레이아웃 맵, 실제 디자인맵, UI 테스트 | A01, W05, W23, 템플릿과 복합 운동 초기 경로 |

## 선택과 위험

- Apple 건강 읽기 권한은 조회 결과로 판정하지 않는다. 연결을 요청할 수 있는지와 실제 기록이 있는지는 독립적이다.
- 기존 요청 완료 사용자는 실행 때 시스템 요청 없이 기존 관측과 제한 접근 범위의 재검증을 이어간다.
- iOS에서 사용자가 시작한 권한 요청은 Watch 세션과 독립적이다. 시뮬레이터에서는 합성 권한 응답으로 DUNE의 허용·거부 후 동작을 검증한다.
- 이미 세션을 시작한 초안의 복구, 로그인, 운동 요약과 앱 실행 중 알림 권한 흐름은 기존 동작을 사용한다.

## 테스트 전략

- 준비도 계산 단위 테스트에 기록 개수와 누락 원인, 최근성, 기록 완비를 추가한다.
- 기존 UI 시드와 별도 옵션으로 연결 안내의 노출, 연결 없이 시작, 준비도 카드 내용을 검증한다. 이 검증 범위는 시뮬레이터의 DUNE 화면이다.
- Watch UI 검사는 Watch에서 직접 시작한 계단 운동의 저장 요약, 실내 달리기의 진행·일시 정지, 근력 운동의 세트 후 휴식을 확인한다. 실제 권한 요청 시점은 Watch 시작 코드에서 확인한다.
