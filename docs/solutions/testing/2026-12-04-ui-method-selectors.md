---
tags: [xctest, ui-test, selector, preflight, watchos]
category: testing
date: 2026-12-04
status: implemented
severity: important
related_files: [scripts/lib/verify-ui-test-log.py, scripts/tests/test_ui_test_runner.py]
related_solutions: [docs/solutions/testing/2026-09-27-change-aware-ui-gate.md]
---

# UI 테스트 선택을 실제 테스트 선언으로 확인

## Problem

iPhone·Watch 실행기의 사전 검사는 선택된 클래스명이 있는 파일에서 메서드명을 검색했다. `WellnessSmokeTests`에 같은 파일의 `WellnessSeededSmokeTests` 메서드를 지정해도 통과했다. `setUpWithError`와 `openWorkoutMenu` 같은 헬퍼, 테스트가 없는 공용 기본 클래스도 허용됐다. Watch 모의 실행에서는 잘못된 메서드 선택 후 시뮬레이터 조회가 시작됐다.

## Solution

공용 `--check-plan` 검사는 최상위 Swift 클래스별로 메서드 집합을 만든다. DUNE UI 테스트의 표준 선언에서 인수와 반환값이 없는 `test` 접두어 인스턴스 메서드를 수집한다. 클래스 선택에는 테스트가 하나 이상 있어야 하며, 메서드 선택은 해당 클래스 집합에 있어야 한다. 구체적으로 지정한 클래스·메서드가 plan 제외 목록에 있는지 계속 검사한다.

```bash
scripts/test-ui.sh --dry-run --only-testing DUNEUITests/WellnessSmokeTests/testSeededToolbarBodyRecordOpensForm
scripts/test-ui.sh --dry-run --only-testing DUNEUITests/WellnessSeededSmokeTests/testSeededToolbarBodyRecordOpensForm
python3 -B -m unittest scripts.tests.test_ui_test_runner scripts.tests.test_plan_ui_tests
```

첫 명령은 메서드 선택 오류로 실행 명령을 만들기 전에 종료한다. 둘째 명령은 유효한 메서드를 사용한 실행 명령을 출력한다. Watch 계약은 모의 도구를 사용해 헬퍼와 공용 기본 클래스가 시뮬레이터 조회 전에 거부되는지 확인한다.

## Prevention

- 여러 suite가 같은 파일을 공유하는 경우에는 양쪽 클래스의 메서드가 바뀌어 선택되지 않는지 검사한다.
- 새 선언 형식을 도입하면 그 선택을 계약에 추가한다. 사전 검사의 범위는 저장소의 최상위 클래스와 들여쓰기 규칙이며, XCTest의 실행 증거는 실행 로그에서 별도로 확인한다.

## Lessons Learned

테스트 선택 검증에는 이름, 클래스 소속, 실행 가능한 메서드 선언이 모두 필요하다. 두 실행기의 공용 검사에서 확인하면 잘못된 선택을 시뮬레이터 할당 전에 발견할 수 있다.
