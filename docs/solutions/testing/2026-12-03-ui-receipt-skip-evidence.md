---
tags: [ui-testing, xctest, selector, skipped-tests, result-json]
category: testing
date: 2026-12-03
status: implemented
severity: important
related_files:
  - scripts/lib/verify-ui-test-log.py
  - scripts/tests/test_ui_test_runner.py
related_solutions:
  - docs/solutions/testing/2026-09-27-change-aware-ui-gate.md
---

# UI 결과 판정에서 제외한 테스트의 통과 기록 처리

## Problem

`--skip-testing` 대상 테스트만 통과한 로그를 iPhone·Watch 공통 검증기에 주면 전체 타깃과 기본 실행이 성공으로 판정됐다. 기존 suite/method 검사는 제외 selector를 적용했지만 전체 실행의 최소 통과 근거는 로그에 나온 모든 통과 기록에서 확인했다.

## Solution

`verify-ui-test-log.py`는 기존 selector 매칭으로 제외 규칙을 적용한 통과 테스트 집합을 만들고, 전체 타깃 및 suite/method 판정에 사용한다. 로그에서 확인한 모든 통과 테스트가 제외 대상이면 종료 코드 1과 실패 JSON을 반환한다. JSON의 `passed_cases`와 `counts`에는 로그에서 관측한 값이 남으므로 실패 원인을 함께 확인할 수 있다.

## Prevention

전체 타깃과 selector 없는 실행에 대해서도 유효한 테스트가 하나 이상 있는지 확인한다. fixture에서 제외된 기록만 있는 실패 사례와 유효한 통과 기록이 함께 있는 성공 사례를 함께 검사한다.

```sh
python3 -B -m unittest scripts.tests.test_ui_test_runner.LogVerifierTests.test_broad_selection_requires_a_passed_case_outside_skips
```

## Lessons Learned

XCTest의 전체 실행·통과 집계는 로그의 관측값이다. 성공 판정에는 요청된 검사와 제외 규칙을 적용한 실행 근거가 필요하다.
