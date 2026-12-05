---
tags: [calendar, workout-plan, healthkit, swiftdata, ios, ipados]
category: architecture
date: 2026-12-05
severity: important
related_files:
  - DUNE/Presentation/Exercise/WeeklyWorkoutPlanView.swift
  - DUNE/Presentation/Exercise/WorkoutCalendarActuals.swift
  - DUNE/Data/HealthKit/WorkoutQueryService.swift
related_solutions:
  - 2026-12-03-workout-menu-saved-record-and-watch-navigation
---
# 계획일과 운동 기록일이 다른 경우의 완료 상세

W15는 계획을 시작한 날짜와 실제 운동을 기록한 날짜를 각각 보존한다. 같은 날에 추가한 별도 운동, 휴식일에 기록한 운동, 자정을 넘긴 운동이 모두 달력에 남아야 한다.

## 저장된 ID로 두 날짜 연결

계획은 기존 저장 완료 코디네이터가 기록한 `completedRecordIDs`를 사용한다. SwiftData에서는 표시 기간의 운동과 선택한 계획의 기록 ID를 함께 조회한다. HealthKit과 로컬 기록이 한 세션을 가리키면 날짜별 실적에는 한 줄을 표시하고, 계획의 완료 상세에서는 연결된 개별 저장 기록을 연다. 기록 행에 표시한 시간과 세트 수는 실제 저장값에서 읽는다.

선택한 계획의 ID가 로컬 및 현재 기간에서 해결되지 않을 때만 DUNE의 근력 기록 메타데이터를 가진 운동을 조회한다. HealthKit 앵커를 따라 페이지를 넘기고 필요한 ID를 찾으면 종료한다. 조회 제한과 오류는 기록을 찾지 못한 경우와 구분한다. 복원된 아카이브와 삭제 표식도 함께 검사한다.

## 회귀 검증

사용자가 저장한 운동은 `WorkoutPlanCompletionCoordinatorTests`가 저장 실패 후 재실행까지 확인한다. `WorkoutCalendarActualsTests`는 기간 밖 완료, 복원된 아카이브, 복수 저장 ID, 삭제 표식, 같은 기간 재조회를 검사한다. W15 UI 검사는 Activity에서 달력을 열어 날짜와 종목을 고른 뒤 완료 기록과 별도 운동의 실제 목적지를 확인한다.

## 접근성 트리에서 목적지 확인

주간 화면의 상위 컨테이너에 식별자를 지정하면 SwiftUI가 내부 스크롤과 개별 운동 링크에도 같은 식별자를 전달할 수 있다. iPhone에서 날짜의 계획·완료 상태가 표시된 뒤 기록으로 이동할 스크롤을 찾지 못했다. 화면 식별자를 기간 제목에 두고 저장 기록과 루틴을 여는 버튼에 각각 식별자를 둔다. 전역 백업 안내가 표시되어도 달력 전환을 쓸 수 있도록 전환 버튼을 기간 제목 아래에 둔다. 새 캡처에는 화면 PNG와 같은 시점의 접근성 트리를 함께 보관한다.

## iPad의 뒤로가기와 가로 화면 캡처

iPad에서는 내비게이션의 첫 버튼이 사이드바 토글일 수 있다. W15 검사는 상세에서 복귀할 위치의 제목과 시스템 뒤로가기 식별자로 버튼을 지정한다. 가로로 회전한 기기는 전체 디스플레이를 캡처해 달력과 선택일 상세를 함께 보존한다. 실제 디자인맵에 두 기기의 통과 화면과 접근성 트리를 각각 등록했다.
