---
tags: [ui-testing, xctest, log-parser, false-positive, result-json]
category: testing
date: 2026-12-04
status: implemented
severity: important
related_files:
  - scripts/lib/verify-ui-test-log.py
  - scripts/tests/test_ui_test_runner.py
related_solutions:
  - docs/solutions/testing/2026-12-03-ui-receipt-skip-evidence.md
---

# UI 테스트 검증에서 접두어가 있는 진단 줄의 부분 일치 차단

## Problem

iPhone과 Watch 실행기는 앱 진단과 XCTest가 섞인 xcodebuild 출력을 공통 검증기에 넘긴다. 검증기가 줄 어디서든 `Test Case ... passed`와 `Executed ...`를 찾았기 때문에 타임스탬프와 프로세스명이 있는 앱 진단 두 줄만으로도 성공 판정을 재현할 수 있었다. 뒤따르는 진단 줄의 숫자가 앞선 XCTest 집계를 덮어쓰는 경우도 있었다.

## Solution

`verify-ui-test-log.py`는 들여쓰기를 제거한 줄의 시작에서만 케이스 성공과 집계 패턴을 확인한다. 단어 경계로 `passedWithIssues` 같은 접두어 일치도 차단한다. 출력에 포함된 실패 문구는 기존과 같이 탐색한다.

## Prevention

진단 문구만 있는 로그, 실제 기록과 진단이 섞인 로그, 들여쓴 skipped 집계를 함께 검증한다. 표준 계약은 아래 명령으로 실행한다.

```sh
python3 -B -m unittest scripts.tests.test_ui_test_runner scripts.tests.test_plan_ui_tests
```

## Lessons Learned

이 검증은 혼합 로그에서 접두어가 붙은 진단 문구의 부분 일치를 차단한다. 앱 출력이 줄 시작부터 XCTest 레코드와 같은 형식이면 텍스트만으로 출처를 확인할 수 없다. 레코드 출처가 필요한 경우 구조화된 XCTest 결과를 확인해야 한다.
