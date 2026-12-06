---
tags: [ui-testing, xctestplan, skip-testing, smoke, preflight]
category: testing
date: 2026-12-06
status: implemented
severity: important
related_files:
  - scripts/lib/verify-ui-test-log.py
  - scripts/tests/test_ui_test_runner.py
related_solutions:
  - 2026-12-05-ui-cli-skip-preflight.md
  - 2026-12-05-ui-plan-target-preflight.md
---

# CLI 제외로 필수 UI 스위트가 비는 경우를 사전에 차단

## Problem

서로 다른 스위트 두 개를 요청하고 하나를 `--skip-testing`으로 제외하면, 기존 사전 검사는 다른 스위트에 실행할 테스트가 있다는 이유로 통과했다. 결과 검증은 요청한 각 스위트에서 통과 사례를 요구하므로 나머지 테스트가 모두 성공해도 실행은 실패했다. CLI가 기본 smoke 스위트의 마지막 메서드를 제외할 때도 같은 문제가 있었다.

## Solution

`verify-ui-test-log.py`는 계획의 포함·제외를 적용한 스위트 집합과 CLI 제외를 추가한 스위트 집합의 차이를 구한다. 그 차이에 요청된 스위트가 있으면 스위트와 계획 이름을 출력하고 시뮬레이터 조회 전에 종료 코드 1을 반환한다. 전체 선택이 비는 경우는 기존 전체 범위 오류를 반환한다. 계획에 원래 없던 기본 smoke 스위트와 CLI로 의도적으로 제외한 단일 메서드는 기존 규칙을 적용한다.

## Prevention

다음 호스트 계약에서 두 실행기의 다중 스위트, 부분 smoke 계획, 스위트 전체 제외, 마지막 메서드 제외 및 명시적 메서드 제외를 대역으로 확인한다.

```sh
python3 -B -m unittest -v scripts.tests.test_ui_test_runner.RunnerIntegrationTests.test_default_and_smoke_plan_preflight_controls_simulator_access
```

## Lessons Learned

유효한 테스트가 전체 요청에 남아 있어도 개별 스위트의 실행 의무는 충족되지 않을 수 있다. 실행 전 검사에서 CLI 제외가 각 스위트에 미치는 영향을 확인하면 시뮬레이터를 준비하기 전에 충돌을 드러낼 수 있다.
