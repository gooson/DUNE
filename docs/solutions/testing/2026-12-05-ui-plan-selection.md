---
tags: [xctestplan, ios, watchos, ui-testing, selected-tests, skipped-tests, preflight]
category: testing
date: 2026-12-05
status: implemented
severity: important
related_files: [scripts/lib/verify-ui-test-log.py, scripts/tests/test_ui_test_runner.py]
related_solutions: [2026-12-04-ui-suite-exclusion-preflight.md, 2026-12-04-ui-method-selectors.md]
---

# UI 테스트 계획에서 명시적으로 선택된 테스트 확인

## Problem

`selectedTests`에 `FixtureTests/testOpen()`만 들어 있어도 `FixtureTests/testClose` 요청이 공용 `--check-plan`을 통과했다. 기존 사전 검사는 `skippedTests`로 판단했으므로 iOS·Watch 실행기가 계획과 맞지 않는 요청의 시뮬레이터 준비를 시작할 수 있었다.

## Solution

`scripts/lib/verify-ui-test-log.py`는 요청한 타깃에서 포함과 제외 목록을 읽고, 메서드 식별자 끝의 선택적 `()`을 정규화한다. 명시적으로 요청한 스위트나 메서드의 후보 중 포함 조건을 충족하고 제외되지 않은 사례가 한 건 이상 있어야 통과한다. 포함 목록이 없는 계획은 기존 제외 규칙을 적용한다.

## Prevention

두 타깃의 명시적 포함·부분 스위트·제외 우선·빈 포함 목록·다른 타깃의 동명 스위트를 공용 계약으로 확인할 수 있다.

```bash
python3 -B -m unittest -v scripts.tests.test_ui_test_runner.LogVerifierTests.test_plan_honors_explicitly_selected_tests
```

## Lessons Learned

테스트 계획을 좁히는 설정을 추가할 때는 스위트의 각 메서드에 포함과 제외를 함께 적용한다. 연결된 사전 검사는 선택 가능 여부를 확인한다. 실제 실행 결과는 이후의 실행기 검증 기록에서 확인한다.
