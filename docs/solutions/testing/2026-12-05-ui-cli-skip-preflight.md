---
tags: [ui-testing, xctestplan, skip-testing, simulator, preflight]
category: testing
date: 2026-12-05
status: implemented
severity: important
related_files:
  - scripts/lib/verify-ui-test-log.py
  - scripts/test-ui.sh
  - scripts/test-watch-ui.sh
  - scripts/tests/test_ui_test_runner.py
related_solutions:
  - 2026-12-05-ui-plan-target-preflight.md
  - 2026-12-03-ui-receipt-skip-evidence.md
---

# UI 실행 전 CLI 제외 규칙 확인

## Problem

`scripts/test-ui.sh --dry-run --skip-testing DUNEUITests`가 종료 코드 0과 xcodebuild 인자를 출력했다. iOS와 Watch 실행기는 CLI 제외를 실제 명령과 후속 로그 검사에 전달했지만 사전 검사에는 전달하지 않았다. 유효한 사례를 모두 제외한 실행도 프로젝트나 시뮬레이터를 준비할 수 있었다.

## Solution

두 실행기는 공통 계획 검사에 실제 실행의 제외 인자를 전달한다. iOS는 명시적 selector로 취소된 기본 smoke 제외를 한 번 계산해 사전 검사와 실제 명령에서 함께 사용한다. 계획의 포함·제외와 요청 범위를 적용한 뒤 CLI 제외로 후보가 모두 제거되면 종료 코드 1과 계획·타깃이 담긴 오류를 반환한다. 일부가 남더라도 CLI 제외로 필수 스위트가 비면 준비 전에 차단한다. [스위트별 검사](2026-12-06-ui-suite-skip.md)에 재현 조건을 기록했다.

## Prevention

실제 기기 준비 전에 종료하는지 가짜 Xcode 도구로 확인한다. 계약은 전체 제외, smoke 범위 제외, 마지막 메서드 제외, 부분 제외, iOS smoke 기본 제외 취소를 함께 검사한다.

```sh
python3 -B -m unittest -v scripts.tests.test_ui_test_runner.RunnerIntegrationTests.test_default_and_smoke_plan_preflight_controls_simulator_access
```

## Lessons Learned

두 실행기의 제외 인자를 사전 검사와 실제 명령에 같은 목록으로 전달하면 결과 로그를 기다리지 않고 빈 실행을 차단할 수 있다. 실행 후 성공 판정에는 여전히 실제 통과 사례와 selector 증거가 필요하다.
