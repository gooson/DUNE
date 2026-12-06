---
tags: [watchos, simulator, runtime-version, preflight, unit-runner]
category: testing
date: 2026-12-06
status: implemented
severity: minor
related_files:
  - scripts/lib/watch-simulator-preflight.py
  - scripts/test-unit.sh
  - scripts/tests/test_watch_simulator_preflight.py
related_solutions:
  - 2026-11-29-watch-latest-preflight.md
---

# Watch 런타임 숫자 버전이 같은 경우의 목적지 선택

## Problem

가용한 같은 이름의 Watch 런타임이 27.0과 27.2일 때 27.0.0 요청은 자동 선택에서 27.2로 넘어갔다. 명시적 이름·OS 요청은 대상이 없다고 종료했다. 두 경로가 버전 원문을 비교했고, 숫자 비교는 최신 런타임을 구할 때만 쓰였다.

## Solution

Watch 사전 검사기의 `parse_version`으로 고정 OS의 요청과 설치 버전을 비교한다. 이름과 OS를 명시하면 숫자로 같은 런타임의 기기를 찾고, 둘 이상이면 ID 지정이 필요하다. 자동 선택은 가용 후보 중 요청한 이름과 숫자 버전을 우선한다. 명시 ID는 기존 ID 검증으로 처리한다. 실행기는 선택한 ID와 복제본의 런타임 식별자 및 기기 유형을 확인한 뒤 부팅한다.

## Prevention

- 같은 이름으로 숫자 버전이 다른 가용 런타임 두 개를 fixture에 넣는다. `27.0`과 `27.0.0`을 양방향으로 바꿔 두 CLI의 결과 ID를 확인한다.
- 이름과 고정 OS를 요청했을 때 다른 패치, 서로 동등한 가용 기기 중복, 명시 ID 우선 처리를 확인한다.
- `python3 -B -m unittest scripts.tests.test_watch_simulator_preflight scripts.tests.test_unit_test_runner`로 목적지 선택과 복제본 전달을 부팅 없이 확인할 수 있다.

## Lessons Learned

OS 문자열은 런타임 비교에 쓰기 전에 숫자로 정규화한다. 복제본 호환성을 판단할 때는 실제 런타임 식별자와 기기 유형을 사용한다.
