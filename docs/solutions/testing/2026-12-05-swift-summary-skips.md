---
tags: [swift-testing, xctest, xcodebuild, test-logs, skipped-tests, cancelled-tests]
category: testing
date: 2026-12-05
status: implemented
severity: minor
related_files:
  - scripts/lib/test-log-summary.py
  - scripts/tests/test_test_log_summary.py
related_solutions:
  - docs/solutions/testing/2026-12-04-unit-pass-evidence.md
  - docs/solutions/testing/2026-10-30-swift-testing-result-summary.md
---

# Swift Testing 요약에 건너뜀과 취소 건수 표시

## Problem

Swift Testing이 테스트 4개 중 1개를 건너뛰면 실행기 요약에는 전체 건수 4개만 표시됐다. 파서는 개별 이벤트를 통과 확인에 사용한 뒤 숫자를 초기화했다. 중단된 실행에 끝 집계가 없으면 이어지는 실행의 집계에 이전 이벤트가 포함될 수도 있었다.

## Solution

공용 파서는 건너뜀과 취소를 개별 이벤트에서 세고 마지막으로 완료된 집계의 양수 건수를 표시한다. 단위 테스트의 통과 확인에는 두 건수의 합계를 사용한다. Swift 실행 시작과 끝에서 다음 집계를 위한 카운터를 초기화한다. XCTest 집계가 마지막이면 기존 건너뜀 숫자를 표시한다.

따옴표 표시명 또는 사유와 상태 문구가 섞일 수 있어 상태는 줄 끝의 완결된 형식으로 확인한다. Swift Testing의 취소 출력은 초 단위 경과 시간 뒤에 선택적인 이슈 요약과 사유를 포함할 수 있다. [Swift Testing 콘솔 메시지 구현](https://github.com/swiftlang/swift-testing/blob/main/Sources/Testing/Events/Recorder/Event.HumanReadableOutputRecorder.swift)

## Prevention

```sh
python3 -B -m unittest scripts.tests.test_test_log_summary
```

전건 취소, 여러 실행의 집계, 중단 후 새 실행, 서로 반대로 읽힐 수 있는 두 표시명을 확인한다. 도구 체인 변경 후 콘솔 포맷이 달라지면 기존 로그와 새 로그를 함께 재생한다.

## Lessons Learned

Swift Testing의 끝 집계에는 건너뜀과 취소 숫자가 따로 들어 있지 않다. 부분 로그나 이벤트가 생략된 출력에서는 해당 숫자를 추정할 수 없다.
