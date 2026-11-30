---
tags: [python-3.9, annotations, simulator, xcodegen, test-runner]
category: testing
date: 2026-11-30
status: implemented
severity: important
related_files:
  - scripts/lib/command-deadline.py
  - scripts/lib/simulator-test-lock.py
  - scripts/lib/worktree-simulator-registry.py
  - scripts/lib/verify-ui-test-log.py
  - scripts/tests/test_unit_test_runner.py
  - scripts/tests/test_ui_test_runner.py
related_solutions:
  - 2026-09-27-simulator-test-serialization.md
  - 2026-10-22-codex-ui-test-bounded-execution.md
---

# macOS 기본 Python에서 테스트 실행기가 시작되지 않는 문제

## Problem

HAL에서 `python3`는 `/usr/bin/python3` 3.9.6이다. 기준 커밋
`fc0f9d109`에서 테스트 시간 제한, 시뮬레이터 잠금과 소유권 등록,
UI 로그 검증의 네 모듈이 함수 정의 시점에 `TypeError`로 종료됐다.
`T | None` 타입 주석의 런타임 평가는 Python 3.10부터 지원된다.
[PEP 604](https://peps.python.org/pep-0604/)

```sh
/usr/bin/python3 --version
/usr/bin/python3 -B scripts/lib/command-deadline.py --seconds 5 -- /usr/bin/true
```

수정 전에는 두 번째 명령이 exit 1을 반환한다. 수정 후에는 제한 시간 안에
자식 명령을 실행하고 exit 0을 반환한다.

## Solution

네 모듈과 관련 계약 테스트 모듈 두 개에 `from __future__ import annotations`를
추가했다. `verify-simulator-ready.py`가 이미 사용하는 방식이다. 타입 주석을
불러올 때 평가하지 않으므로 같은 Python으로 CLI와 테스트 모듈을 실행할 수 있다.

UI 실행기 fixture에는 `--no-regen`의 도구 존재 확인용 XcodeGen 대역을 뒀다.
실제 재생성까지 요청되면 대역이 실패한다. 이로써 Xcode와 simctl을 모의 실행하는
계약 테스트가 호스트의 XcodeGen 설치에 의존하지 않는다.

## 검증

```sh
/usr/bin/python3 -B -m unittest \
  scripts/tests/test-command-deadline.py \
  scripts/tests/test-simulator-test-lock.py \
  scripts/tests/test-simulator-worktree.py \
  scripts.tests.test_ui_test_runner \
  scripts.tests.test_unit_test_runner \
  scripts.tests.test_watch_simulator_preflight
```

Python 3.9.6에서 121개 계약 테스트가 통과했다. 여기에는 시간 제한과 자식 종료,
잠금 동작, 시뮬레이터 소유권, iOS·Watch UI 결과 판정이 포함된다. iOS·Watch
단위 실행기와 iOS UI 실행기의 dry-run 및 셸 구문도 확인했다. 실제 앱 빌드와
시뮬레이터 실행은 이 도구 검증 범위에 포함하지 않았다.

## Prevention

- 타입 주석을 변경한 실행기 helper는 지원할 호스트 Python에서 직접 시작하고,
  해당 스크립트를 불러오거나 자식으로 실행하는 기존 계약을 확인한다.
- 재생성을 피하는 fixture는 경로 확인용 대역을 제공하고 예상 밖 실제 실행을 실패시킨다.

## Lessons Learned

함수 주석 오류는 명령 인자를 읽기 전에 발생할 수 있다. 구문 검사와 새 Python에서의
테스트만으로는 기본 인터프리터에서 시작할 수 있는지 확인할 수 없다.
