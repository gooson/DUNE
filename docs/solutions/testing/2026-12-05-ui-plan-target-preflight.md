---
tags: [xctestplan, ios, watchos, ui-testing, smoke, preflight]
category: testing
date: 2026-12-05
status: implemented
severity: important
related_files: [scripts/lib/verify-ui-test-log.py, scripts/test-ui.sh, scripts/test-watch-ui.sh, scripts/tests/test_ui_test_runner.py]
related_solutions: [2026-12-05-ui-plan-selection.md, 2026-12-04-ui-suite-exclusion-preflight.md]
---

# UI 전체 타깃과 기본 smoke 계획을 시뮬레이터 준비 전에 확인

## Problem

전체 타깃 selector는 계획 사전 검사에서 건너뛰었고, 기본 iOS·Watch 실행에는 명시 selector가 없어 검사 자체가 호출되지 않았다. 대상 타깃이 빠졌거나 포함·제외 설정으로 실행 가능한 테스트가 0개여도 실행기가 시뮬레이터를 조회했다. 기본 smoke 모드에는 별도의 selector가 있어, 전체 타깃에 테스트가 남아 있어도 smoke 범위는 비어 있을 수 있었다.

## Solution

- 두 실행기가 기기 조회 및 프로젝트 재생성 전에 공용 계획 검사를 호출한다.
- 전체 타깃에는 해당 계획 항목이 필요하다. 포함·제외 조건이 있으면 조건을 함께 만족하는 XCTest 메서드가 하나 이상 있어야 한다.
- 기본 smoke 검사와 실제 실행이 동일한 smoke selector 목록을 공유한다. 기본 smoke 범위에는 실행 가능한 사례가 적어도 하나 있으면 사전 검사를 통과한다. 명시적 selector마다 실행 가능 여부를 확인하는 계약과 실행 이후 결과 증빙은 별도 단계에서 적용한다.

## Prevention

다음 호스트 계약은 두 플랫폼의 빈 계획, smoke 외 테스트만 있는 계획과 일부 smoke 테스트가 남은 계획을 가짜 Xcode 도구로 확인한다.

```sh
python3 -B -m unittest -v \
  scripts.tests.test_ui_test_runner.LogVerifierTests.test_whole_target_plan_requires_eligible_tests \
  scripts.tests.test_ui_test_runner.RunnerIntegrationTests.test_default_and_smoke_plan_preflight_controls_simulator_access
```

## Lessons Learned

테스트 실행 전의 계획 검사는 선택한 범위에서 실행할 후보가 있는지 확인한다. 실행 후의 결과 검증은 실제로 수행한 테스트와 누락된 선택자를 기록한다. 기본 모드의 선택 목록을 두 곳에서 독립적으로 관리하면 이 두 검사가 다른 범위를 확인하게 된다.
