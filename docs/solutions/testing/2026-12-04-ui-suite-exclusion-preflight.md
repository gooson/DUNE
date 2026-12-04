---
tags: [xctestplan, ui-testing, watchos, selector, skipped-tests, preflight]
category: testing
date: 2026-12-04
status: implemented
severity: important
related_files: [scripts/lib/verify-ui-test-log.py, scripts/tests/test_ui_test_runner.py]
related_solutions: [2026-12-04-ui-method-selectors.md, 2026-12-03-ui-receipt-skip-evidence.md]
---

# 모든 메서드가 제외된 UI 테스트 스위트의 사전 차단

## Problem

테스트 계획에서 스위트 자체를 제외하면 공통 `--check-plan` 명령이 실패했다. 같은 스위트의 메서드를 개별적으로 모두 제외하면 스위트 선택자가 허용됐다. iOS·Watch 실행기는 이 검사를 통과한 후에 기기를 준비하므로 실행할 테스트가 없는 선택에도 시뮬레이터 준비가 시작될 수 있었다. 여러 타깃이 있는 계획에서는 다른 타깃의 동명 스위트 제외가 정상 선택을 막을 수도 있었다.

## Solution

`check_plan`은 요청한 타깃에 해당하는 제외 규칙을 적용한다. 명시적으로 선택한 스위트는 기존 Swift 메서드 인덱스에서 후보를 찾는다. 기존 접두사 비교를 적용해 후보가 전부 제외되면 계획과 선택자를 표시하고 종료 코드 1을 반환한다. 일부만 제외된 스위트는 실행할 후보가 남으므로 허용한다.

## Prevention

- 다음 계약은 iOS와 Watch 각각에서 스위트 전체 제외, 개별 메서드 전부 제외, 일부 제외, 정확한 메서드 선택 및 다른 타깃의 제외를 확인한다.

  ```bash
  python3 -B -m unittest scripts.tests.test_ui_test_runner.LogVerifierTests.test_plan_checks_whether_the_requested_suite_has_any_eligible_methods
  ```

- 선택자 변경을 리뷰할 때 메서드가 하나라도 남는지 확인한다. 실제 실행을 증명할 때는 실행 로그와 통과 기록을 확인한다.

## Lessons Learned

스위트 선택의 유효성은 스위트 이름과 발견된 테스트 선언, 선택한 타깃의 제외 규칙을 함께 봐야 판단할 수 있다.
