---
tags: [unit-testing, xctest, swift-testing, skipped-tests, xcodebuild]
category: testing
date: 2026-12-04
status: implemented
severity: important
related_files:
  - scripts/test-unit.sh
  - scripts/lib/test-log-summary.py
  - scripts/tests/test_unit_test_runner.py
  - scripts/tests/test_test_log_summary.py
related_solutions:
  - docs/solutions/testing/2026-10-30-unit-test-selection.md
  - docs/solutions/testing/2026-10-30-swift-testing-result-summary.md
---

# iOS·Watch 단위 테스트의 전건 스킵 판정

## Problem

xcodebuild 종료 코드가 0이면 단위 테스트 실행기는 양수 실행 건수를 성공으로 인정했다. XCTest에서 `Executed 1 test, with 1 test skipped and 0 failures`는 실제로 통과한 테스트가 0건인데도 이 조건을 만족했다. Swift Testing 2403에서도 비활성 테스트 한 건만 선택하면 스킵 줄 다음에 양수 건수의 성공 요약이 출력됐다.

## Solution

`scripts/test-unit.sh`가 공용 로그 도구에 `--require-pass`를 전달한다. 파서는 줄 시작의 집계 기록만 사용한다. XCTest에서는 실패가 0이고 실행 건수가 스킵보다 커야 한다. Swift Testing에서는 성공 집계의 건수가 해당 집계 전의 개별 스킵·취소 기록 수보다 커야 한다. 집계를 지나면 Swift Testing 스킵 카운터를 초기화한다. XCTest 0건과 Swift Testing 양수 통과가 함께 있는 로그도 지원한다.

xcodebuild가 nonzero로 끝나면 실행기가 원래 종료 코드를 반환한다. 공용 도구의 기본 호출은 UI 실행기에 사람이 읽는 요약을 제공하고, UI 실행 성공 판정은 기존 전용 검증기가 수행한다. Swift Testing의 텍스트에 스킵 이벤트가 누락되면 이 집계만으로 스킵 여부를 식별할 수 없다.

## Validation

```sh
python3 -B -m unittest scripts.tests.test_unit_test_runner scripts.tests.test_test_log_summary scripts.tests.test_ui_test_runner
```

양 플랫폼의 모의 xcodebuild 진입점에서 전건 스킵과 부분 스킵, 실패 종료와 혼합 프레임워크 로그를 검증한다. 독립 macOS SwiftPM 예제의 Swift Testing 2403 로그 두 개를 파서에 재생해 전건 스킵은 1, 일부 통과는 0을 반환하는 것을 확인했다.

## Prevention

테스트 실행기에서 실행·발견 건수를 통과 건수로 사용할 때는 스킵만 있는 입력과 실제 통과가 섞인 입력을 쌍으로 확인한다. xcodebuild 출력 형식이 바뀌면 해당 도구 체인의 로그를 캡처해 파서로 재생한다.

## Lessons Learned

두 프레임워크 모두 성공 종료와 양수 집계를 출력하면서 모든 테스트를 건너뛸 수 있다. Swift Testing의 건너뜀은 집계가 아니라 개별 이벤트를 확인해야 한다. [Swift Testing 출력 구현](https://github.com/swiftlang/swift-testing/blob/main/Sources/Testing/Events/Recorder/Event.HumanReadableOutputRecorder.swift)
