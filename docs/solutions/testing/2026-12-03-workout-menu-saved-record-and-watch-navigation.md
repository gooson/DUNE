---
tags: [workout-plan, watchos, xcuitest, persistence, accessibility]
category: testing
date: 2026-12-03
severity: important
related_files:
  - DUNEUITests/Full/ActivityExerciseRegressionTests.swift
  - DUNEWatchUITests/Smoke/WatchWorkoutMenuUITests.swift
  - DUNE/Data/Persistence/WorkoutPlanCompletionCoordinator.swift
related_solutions:
  - 2026-10-19-watch-home-start-scroll-visibility.md
---

# 운동 메뉴에서 저장한 기록을 다시 열고 Watch에서 계획 시작하기

## 증상과 원인

iPhone에서 운동을 저장한 뒤 앱을 다시 열면 계획은 완료로 표시되지만 기록 목록은 비어 있었다. 테스트에서 사용하는 계획 파일은 다음 실행에도 남았고, 운동 기록을 담은 메모리 저장소는 재실행 때 새로 생성됐다. 디스크 저장소로 확인하자 기록이 나타났지만 행 가운데 빈 공간을 눌러도 상세가 열리지 않았다.

Watch에서는 홈의 운동 메뉴가 접근성 트리에 있어도 실제 탭이 백업 경고에 닿았다. 메뉴에 진입한 뒤에도 목록의 아래쪽에 있는 행은 일부만 보인 상태에서 탭할 수 있었다.

## 수정

- iPhone 재실행 테스트는 운동 기록을 디스크에 저장한다. 계단 목표 레벨 3을 확인한 후 사용자가 직접 입력한 레벨 2를 저장한다. 완료 계획에 연결된 기록 한 건의 식별자와 종목, 운동 시간, 상세의 레벨 이력을 확인한다. 운동 행은 `contentShape(Rectangle())`로 가운데 여백까지 탭을 받는다.
- Watch 백업 경고는 하단에서 상세를 열 수 있다. 일반 상태와 경고 상태를 각각 실행해 운동 시작 버튼과 경고를 독립적으로 누른다. 운동 검색 결과가 화면 안에 들어온 뒤 캡처한다.
- 계획에 추가하면 선택한 행에 저장 날짜가 표시된다. 운동을 시작하기 전에 계획이 바뀌면 원래 계획에 대한 연결을 재검사한다. 저장 후 계획 연결만 실패한 경우 두 플랫폼 모두 공유 코디네이터가 재시도에 필요한 ID를 디스크에 남긴다.

## 재현과 확인

| 경로 | 확인할 결과 |
|---|---|
| iPhone 또는 Watch에서 28분 입력 → 계단 25분 선택 | 3분 남음. Watch에서 모두 보기를 열면 15분 달리기와 5분 걷기도 선택 가능 |
| iPhone 계단 운동 → 기록 레벨 입력 → 저장 → 재실행 → 완료 기록 누르기 | 운동 상세의 실제 레벨과 경과 시간이 저장 전 요약과 일치 |
| Watch 홈에서 백업 경고 열기 → 닫기 → 운동 메뉴 열기 | 두 액션을 각각 실행할 수 있음 |
| Watch에서 운동 추가 → 준비 → 미리보기 | 저장한 날짜를 읽을 수 있고 기존 시작 화면으로 이동 |

같은 테스트 과정에서 제목만 찾으면 빈 기록 화면도 통과한다. 재실행 검증에는 기록 식별자와 실제 저장 수치를 함께 사용한다. 워치의 하단 버튼은 화면을 스크롤한 뒤 탭해 도착 화면을 확인한다.

구현한 경로와 검증 범위는 [운동 메뉴 흐름도](../../design/layout-map/workout-menu-flow.html)와 [iPhone·Watch 실제 화면](../../design/phone-design-map/actual/workout-menu-flow-2026-12-03/index.html)에 정리했다.
