---
tags: [healthkit, watchos, stair-climbing, flights-climbed, workout-sync, step-count, paused-workout]
category: general
date: 2026-12-12
severity: important
status: implemented
related_files:
  - DUNE/Domain/Models/WorkoutActivityType.swift
  - DUNEWatch/Managers/WorkoutManager.swift
  - DUNEWatch/Views/SessionSummaryView.swift
  - DUNE/Data/Persistence/Models/ExerciseRecord.swift
related_solutions:
  - flights-climbed-tracking.md
  - 2026-03-05-watch-cardio-step-count-collection.md
---

# 천국의 계단 걸음 기반 추정 층수

## Problem

천국의 계단 운동에서 Watch가 걸음 수를 받았어도 운동 종료·상세에 층수가 비어 있었다. 진행 화면은 기구 레벨을 표시했고 층수 표시는 HealthKit의 별도 flightsClimbed 수신에 의존했다. 제자리 계단 기구는 기구 연동 없이 이 표본을 제공하지 않을 수 있다.

## Solution

- 기구 운동인 stairClimbing에만 Watch 운동 빌더의 누적 걸음을 적용한다. 처음 센 1~15걸음은 1층 미만이며, 시안과 동일하게 16칸당 1층을 가정한다. 걸음 데이터가 없으면 추정치도 없다.
- 일시정지 경계에서 빌더 누적값을 읽고 정지 구간 증가를 제외한다. 복구 시 정지 경계를 잃으면 신뢰할 수 있는 층수 표본을 기다린다. 최종 운동 통계가 도착하면 측정 층수와, 정지 상태로 끝낸 경우를 제외한 걸음 누계를 확인한다.
- 일시정지 중 종료 요청이 오면 `StairMachineStepCounter.endWhilePaused()`를 호출한 뒤 정지 상태를 정리한다. 종료 콜백에서 정지 플래그가 해제돼도 추정값은 고정된다. 예를 들어 활동 중 320걸음을 센 뒤 정지 구간에 누계가 400과 432로 늘어도 추정은 20층이다.
- 추정값과 수정 시각을 가진 계기판 값은 ExerciseRecord의 optional 필드에 저장한다. 상세의 표시 순서는 계기판 수정, 유효한 운동 층수, 걸음 기반 추정이다. iPhone에서 로컬 기록과 연결된 운동의 계기판 값을 수정할 수 있다.
- Watch는 같은 운동 기록 ID로 완료 메시지를 재전송한다. iPhone은 도착 순서가 달라도 수정 시각을 비교하고 동일 운동의 기록을 갱신한다. 층수만 수정한 완료 메시지는 기존 운동 강도 평가를 다시 적용하지 않는다.

## Verification

Watch에서 합성 1,280걸음을 추정 80층으로 표시하고 종료 요약과 계기판 입력 화면을 확인했다. iPhone·iPad·Duo 접힘·펼침의 DUNE 운동 상세에서 82층을 저장했고, Apple 건강에서 가져온 층수 표본 없는 운동은 미기록 문구를 표시했다. [실제 화면과 테스트 출처](../../design/phone-design-map/actual/stair-floors-2026-12-12/index.html)

Watch에서 일시정지한 뒤 운동을 종료하는 흐름을 다시 실행했다. 두 종류의 늦은 누계도 별도 계산 검사로 확인했다.

Duo 펼침은 테스트 전후 내부 화면을 조회했다. 기본 XCTest 화면 첨부가 비활성 패널을 잡아, 체크포인트에서 활성 화면의 원본을 별도로 수집했다. 실제 Watch의 기구 운동 중 표본 수집과 짝지은 장치 간 전송은 시뮬레이터와 구분한다.

## Prevention

- 걸음과 층수의 단위를 별도로 유지한다. 실제 계단과 기구 종목을 각각 검사한다.
- 미수신, 1층 미만, 추정, 측정값 도착, 사용자 수정, 일시정지·복구, 재전송을 별도 상태로 검증한다.
- HealthKit의 일일 활동 층수에는 DUNE 추정치나 계기판 입력을 합산하지 않는다.
- Watch 기록·WatchConnectivity DTO·iPhone 저장·백업에 같은 optional 필드를 전달하고, 필드 추가 전에 생성된 기록도 확인한다.

## Lessons Learned

- stepCount가 들어오는지와 flightsClimbed가 들어오는지는 서로 다른 검증 항목이다. 추정치의 출처를 앱 안에서 보존하면 건강 원본의 측정값과 구분할 수 있다.
- 운동 종료 시 마지막 라이브 콜백으로 저장 값을 확정하면 뒤늦게 도착한 표본을 놓칠 수 있다.
- 데이터가 없는 상태와 1층 미만을 구분하면 진행 중 0층처럼 보이는 혼란을 줄일 수 있다.

[계산·표시 계획](../../plans/2026-12-12-stair-floor-estimate.md) · [Watch·iPhone 상태별 시안](../../design/theme-map/themes/dune-workout-metric-recording.html)
