---
tags: [swift-testing, xcodebuild, test-logs, sf-symbols, ci]
category: testing
date: 2026-12-05
status: implemented
severity: minor
related_files:
  - scripts/lib/test-log-summary.py
  - scripts/tests/test_test_log_summary.py
related_solutions:
  - docs/solutions/testing/2026-12-02-test-failure-summary.md
  - docs/solutions/testing/2026-12-05-swift-summary-skips.md
---

# Swift Testing의 SF Symbols 실패 로그에서 소스 위치 보존

## Problem

실패 실행의 집계는 일반 유니코드와 SF Symbols를 모두 읽었지만, 상세 진단은 일반 유니코드 기호만 인식했다. SF Symbols 형식에서는 종료 코드 65와 테스트 수가 표시돼도 실패한 기대식과 파일 위치를 놓쳤다. 통과·스킵·경고에 섞인 `error:`는 일반 오류 규칙에 잡혔다.

## Solution

Swift Testing의 두 기호 형식을 공용 로그 요약기의 이벤트 판정에 포함한다. 실패 이벤트는 원본 줄을 넘겨 기존의 최초 이슈 보존 및 길이 제한을 적용한다. 다른 Swift 이벤트를 먼저 식별해 일반 오류 검색에 넘기지 않는다. [Swift Testing 기호 정의](https://github.com/swiftlang/swift-testing/blob/main/Sources/Testing/Events/Recorder/Event.Symbol.swift#L69-L88)

## Verification

```sh
python3 -B -m unittest scripts.tests.test_test_log_summary scripts.tests.test_unit_test_runner scripts.tests.test_ui_test_runner
```

호스트 계약 112개가 통과했다. 이전 iOS CI 로그의 실패 줄을 발췌해 원본과 SF Symbols 기호로 바꾼 입력을 각각 재생했다. SF Symbols 입력에서도 같은 파일·줄·열이 표시됐으며, 네 번의 비교에서 모두 테스트 수 2,989개와 실패 종료 코드 65가 일치했다.

## Prevention

Swift Testing 콘솔 기호를 추가할 때 성공과 실패 양쪽을 검증한다. 실패 샘플에는 파일·줄·열을 넣고, 비실패 샘플에는 `error:`를 넣어서 일반 컴파일 오류와 구별되는지 확인한다.

## Lessons Learned

하나의 콘솔 형식이 집계에 인식되어도 개별 이벤트가 처리된다는 보장은 없다. 집계와 상세 판정에서 공통으로 쓰는 기호 집합을 공유한다.
