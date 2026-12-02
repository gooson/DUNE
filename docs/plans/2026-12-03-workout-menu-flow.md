---
topic: workout-menu-flow
date: 2026-12-03
status: approved
---

# iPhone과 Apple Watch 운동 메뉴

## 사용자 경로와 검증 기준

| 진입 | 동작 | 종료 |
|---|---|---|
| Today 또는 워치 운동 메뉴 → 오늘 계획 | 실제로 수집한 준비도 근거를 확인하고 원안 또는 축소안 선택 | 기존 운동 준비 → 명시적으로 시작 |
| Train 또는 워치 → 주간 계획 | 날짜별 여러 운동 추가, 미계획과 지정 휴식 구별 | 계획에 저장하거나 준비로 이동 |
| 운동 준비 → 계단 20분 또는 25분 | 준비/집중/회복/마무리 구간별 남은 시간과 목표 레벨 표시 | 기존 종료 확인과 실제 저장 → 최근 기록 |
| 운동 메뉴 → 가능한 시간 | 임의의 양의 정수 분 입력, 워치 +/- 및 크라운, 예산 이내의 루틴과 남는 시간 | 계획에 추가 또는 운동 준비 |
| 시작 전 → 몸 상태 | 선택 입력하고 피로/부위별 불편함을 측정 근거와 구분 | 원안 유지 또는 대안 준비 |
| 운동 메뉴 → 최근 기록 | 실제 저장한 세션의 종목별 지표 열기 | 상세 닫기 → 목록 |
| 워치 → 계획 변경 알림 | 예정된 미완료 운동의 추천이 실제 측정 갱신으로 바뀌면 한 번 알림 | 변경 반영 또는 유지 → 닫기 |

## 구현 순서와 영향 파일

1. 공유 모델 WorkoutMenuRoutine 및 운동별 실제 카탈로그 ID, 양의 정수 시간 필터, 계단 구간 계산과 회귀 테스트. DUNE/Domain/Models, DUNE/project.yml, DUNETests.
2. WeeklyWorkoutPlan의 기존 날짜/템플릿 저장값을 호환하고 다중 항목, 휴식, 완료와 식별 가능한 세션을 표현한다. iPhone 기존 템플릿 링크와 위젯을 유지한다. WatchConnectivityModels, WatchSessionManager, WatchConnectivityManager에서 동일 계획의 저장과 재전송에 대응한다.
3. DashboardView/ActivityView에 운동 메뉴 진입점, 실제 준비도와 몸 상태 선택, 사용자 지정 시간 입력을 연결한다. ExerciseStartView, 기존 근력/유산소 운동 화면 및 저장 동작을 재사용한다.
4. CarouselHomeView와 WatchRoute에 메뉴를 추가한다. WorkoutPreviewView, WorkoutManager, SessionPagingView, SessionSummaryView에서 실제 운동 시간 기준 구간·햅틱 및 저장을 처리한다. 목표 레벨과 사용자가 기록한 레벨은 따로 유지한다.
5. 새 측정에 따른 동일 추천 반복, 완료된 계획, 알림 취소, 네트워크 단절, 다중 세션 완료 및 기록 조회를 검증한다. 운동 데이터가 없을 때 안내와 휴식일을 구분한다.
6. 두 플랫폼 문자열, 접근성, UI 테스트, 메뉴 흐름 문서, diff 리뷰와 빌드/테스트 증거를 정리한다.

## 재사용할 코드와 조사

WeeklyWorkoutPlanView와 WorkoutPlanWidgetPublisher는 같은 로컬 계획을 읽는다. CarouselHomeView의 기존 최근 카드는 빠른 시작이다. Watch SessionSummaryView는 저장 후 완료 전달을 큐에 넣는다. docs/solutions/general/2026-03-08-watch-template-sync-background-request.md 및 docs/solutions/testing/2026-11-07-weekly-workout-plan-w15-held.md의 재진입과 위젯 제약을 확인했다. WatchConnectivity의 최신 스냅샷과 사용자 동작은 서로 다른 전달 보장이 필요하다.

## 테스트 전략과 위험

- 0, 음수, 소수, 문자, 1, 27, 큰 양의 분 입력과 루틴 경계, 각 인터벌의 시작/끝/총합, 일시정지와 재개.
- 저장 전 닫기 및 빈 운동은 완료 처리하지 않는다. 같은 운동이 같은 날 여러 번 있어도 명시적 항목 ID로 연결한다. 실제 기록이 없는 지표는 비어 있다.
- 레거시 계획 읽기, 빈 날/휴식, 중복 전달, 끊긴 연결, 오래된 알림, 준비도 데이터 없음.
- 독립 시뮬레이터에 iOS/watchOS 타깃을 빌드하고 실제 메뉴 상호작용과 화면을 검증한다. 장비 조작, 실기기 햅틱과 실제 백그라운드 전달은 별도 실물 증거가 필요하다.
- 기존 정상 타깃과 사용 중인 기기를 보존한다. 코드 diff 기반 리뷰, PR 연결 및 검증 결과를 기록한다.

## 전체 메뉴 흐름도

```mermaid
flowchart TD
    today["iPhone · 오늘의 예정 운동"] --> menu["운동 메뉴"]
    train["iPhone · 운동 탭"] --> menu
    wrist["Apple Watch · 홈"] --> menu
    menu --> scheduled["오늘 계획"]
    menu --> week["주간 계획 · 날짜 선택"]
    menu --> time["가능한 시간 · 분 직접 입력"]
    menu --> recent["최근 운동"]
    time --> matches{"시간 안에 끝나는 운동"}
    matches -->|없음| time
    matches -->|선택| choice["운동 시간과 남는 시간 확인"]
    choice -->|계획에 추가| week
    choice -->|지금 준비| prep["운동 준비"]
    scheduled -->|미완료| compare["원안과 준비도 기반 추천 확인"]
    compare -->|사용자가 선택| prep
    week -->|미완료 운동 선택| prep
    week -->|빈 날을 휴식일로 지정| rest["휴식일 저장"]
    week -->|완료한 운동| record["저장된 운동 상세"]
    scheduled -->|완료한 운동| record
    prep -->|선택 사항| check["몸 상태와 뻐근한 부위 입력"]
    check -->|대안 선택 또는 기존 운동 유지| prep
    prep -->|시작| live["기존 근력·유산소 세션"]
    live -->|계단| stair["준비 → 집중·회복 반복 → 마무리"]
    stair --> finish["운동 종료"]
    live --> finish
    finish -->|계속 운동| live
    finish -->|기록 저장 성공| recent
    recent --> record
    record -->|뒤로| recent
    notice["Apple Watch · 계획 조정 알림"] --> review["유효한 예정 운동과 변경안 비교"]
    review -->|적용 또는 유지| closed["결정 저장 · 검토 종료"]
```

계획에 운동을 추가하면 달력에 예정 항목이 생긴다. 운동 기록은 운동을 실제로 실행하고 저장했을 때 생긴다. 예를 들어 27분 검색에서 25분 계단을 고르면 2분이 남는다. 인터벌 화면의 레벨 7은 다음 집중 구간의 목표다. 운동 기록에는 사용자가 실제로 입력한 레벨이 남는다. 같은 날 같은 운동을 두 번 계획하면 각 항목은 서로 다른 완료 기록을 가리킨다.
