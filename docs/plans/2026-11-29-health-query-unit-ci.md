---
topic: Health Query unit test failure
tags: [ci, swift-testing, concurrency, health-query]
date: 2026-11-29
category: plan
status: implemented
confidence: high
related_solutions:
  - docs/solutions/testing/2026-11-15-ci-model-evaluations-and-watch-readiness.md
related_brainstorms:
  - docs/brainstorms/2026-10-30-siri-health-queries-xcode-27-2-research.md
---

# Health Query 단위 테스트 안정화

## 배경

[링크된 iOS CI](https://github.com/gooson/DUNE/actions/runs/46213245977/job/141191437876)는 2,927개 중 1개가 실패했다. `HealthQueryViewModelTests.explainsComparison`은 `.generated`를 기대했지만 `.notRequested`를 읽었다. 같은 실행의 Watch 작업은 통과했다. 비교 설명은 stub assistant를 사용하지만, ViewModel의 Task와 assistant actor의 작업에 20번의 `Task.yield()`만 허용한다.

11월 28일 KST의 [iOS 단위 CI 컴파일 실패](https://github.com/gooson/DUNE/actions/runs/46117647314/job/140895181404)는 후속 커밋 `f2961ce39`에서 `WorkoutSummary: Codable`을 추가해 수정했다. [후속 iOS·Watch CI](https://github.com/gooson/DUNE/actions/runs/46119473061)는 모두 통과했고 현재 `main`에도 해당 커밋과 적합성이 있다.

## 요구사항과 접근

- 단조 시계로 제한 시간을 정하고, 테스트가 잠깐씩 대기하며 ViewModel 완료 상태를 확인한다.
- 같은 스위트의 조회 테스트에도 같은 대기 방식을 적용한다. 비교 설명 완료 후 설명 내용과 두 측정값을 확인한다.
- 기존 프로토콜 stub과 ViewModel 진입점을 유지한다. 테스트 전용 Task 핸들을 공개하면 앱 코드 변경이 필요하다. `Task.yield()` 횟수를 늘려도 실행 순서에 대한 의존이 남는다.

## 영향 파일

| 파일 | 변경 |
| --- | --- |
| `DUNETests/HealthQueryViewModelTests.swift` | 조회·설명 완료 대기와 비교 결과 검증 |
| `docs/solutions/testing/2026-11-29-health-query-async-unit-tests.md` | 두 CI 실패의 해결과 테스트 작성 기준 기록 |

## 구현 단계와 테스트 전략

1. 조회 성공·실패와 비교 준비에 쓰인 고정 횟수 대기를 교체한다. 성공 또는 실패로 끝나면 검증문이 실제 상태를 확인한다.
2. 비교 로딩을 확인한 뒤 설명을 요청한다. 설명 시작과 완료, 설명 상태·텍스트와 두 측정값을 확인한다.
3. 전용 시뮬레이터에서 1,200초 실행 예산으로 `scripts/test-unit.sh --ios-only --only-testing DUNETests/HealthQueryViewModelTests`를 실행한다. 스위트 결과와 최종 PR CI를 확인한다. 변경 범위는 단위 테스트와 문서다.

## 경계 조건과 리스크

| 상황 | 기대 결과 |
| --- | --- |
| assistant actor가 기존 yield 횟수 이후 실행 | 제한 시간 안에 완료하면 생성 설명을 확인한다. |
| 조회 또는 설명이 완료되지 않음 | 5초 제한 시간에 해당 작업 이름과 함께 실패한다. |
| 조회 또는 설명이 기대와 다른 결과로 완료 | 대기를 종료하고 검증문이 실제 결과를 보고한다. |
