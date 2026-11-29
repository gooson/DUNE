---
tags: [ci, swift-testing, concurrency, health-query]
category: testing
date: 2026-11-29
status: implemented
severity: important
related_files:
  - DUNETests/HealthQueryViewModelTests.swift
  - DUNE/Presentation/HealthQuery/HealthQueryViewModel.swift
related_solutions:
  - docs/solutions/testing/2026-11-15-ci-model-evaluations-and-watch-readiness.md
  - docs/solutions/testing/2026-03-12-ci-test-failure-batch-fix.md
---

# Health Query 단위 테스트에서 비동기 작업 완료 기다리기

## Problem

[11월 29일 iOS CI](https://github.com/gooson/DUNE/actions/runs/46213245977/job/141191437876)에서 `HealthQueryViewModelTests.explainsComparison`만 실패했다. 설명 상태가 `.generated`로 바뀌기 전에 `.notRequested`를 읽었다. [직전 iOS CI](https://github.com/gooson/DUNE/actions/runs/46177486863/job/141079453255)에서는 같은 테스트를 포함해 2,927개가 통과했다. 두 실행 사이에 문서만 바뀌었다.

테스트는 ViewModel의 Task가 쿼리를 마치고 별도 assistant actor가 설명을 돌려줄 때까지 최대 20번 `Task.yield()`로 기다렸다. 이 횟수는 Task나 actor가 그 안에 실행된다는 보장을 주지 않는다.

[11월 28일의 iOS 컴파일 실패](https://github.com/gooson/DUNE/actions/runs/46117647314/job/140895181404)는 `NearbyWorkoutHistory.Entry`가 감싸는 `WorkoutSummary`에 `Codable` 적합성이 없어 발생했다. 후속 커밋 `f2961ce39`에서 적합성을 추가했으며, [후속 iOS·Watch CI](https://github.com/gooson/DUNE/actions/runs/46119473061)가 통과했다.

## Solution

- 조회 테스트는 로딩이 끝날 때까지 기다린 뒤 성공 또는 실패 상태를 검증한다.
- 비교 설명 테스트는 비교 결과가 로드된 것을 확인한 뒤 설명을 요청한다. `isExplaining`이 내려가면 생성 상태, 설명 텍스트, 현재 값 12와 비교 값 10을 검증한다.
- 공통 대기 함수는 `ContinuousClock`의 5초 제한과 10ms 간격을 사용한다. 완료되지 않으면 대기 중인 작업 이름을 테스트 실패에 표시한다.
- Xcode 27.2와 iOS 27.2 전용 시뮬레이터에서 `DUNETests/HealthQueryViewModelTests` 5개가 모두 통과했다. 실패와 건너뜀은 0개였다.

## Prevention

비동기 ViewModel 테스트에서는 완료를 나타내는 상태를 지정하고, 실패 진단이 있는 제한 시간을 둔다. 데이터를 보존해야 하는 작업은 완료 플래그와 함께 실제 값을 검증한다. 단위 테스트에는 주입 가능한 stub을 사용해 모델 실행 환경과 분리한다.

## Lessons Learned

같은 테스트 소스로 성공과 실패가 번갈아 나타나면 두 실행의 커밋과 실패 순간의 실제 상태를 비교한다. 이 사례에서는 설명 대기 이후에도 `.notRequested`였다는 로그가 ViewModel 작업의 완료 시점을 확인하게 했다.
