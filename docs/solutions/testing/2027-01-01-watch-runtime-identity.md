---
tags: [watchos, simulator, runtime-identity, preflight, unit-runner]
category: testing
date: 2027-01-01
status: implemented
severity: minor
related_files:
  - scripts/lib/watch-simulator-preflight.py
  - scripts/tests/test_watch_simulator_preflight.py
  - scripts/test-unit.sh
related_solutions:
  - 2026-12-06-watch-runtime-version.md
  - 2026-11-29-watch-latest-preflight.md
---

# Watch 런타임 식별자가 중복될 때 실행 중단

## Problem

모의 simctl 목록에서 같은 Watch 식별자의 사용 불가 항목과 사용 가능 항목을 바꾸어 배치하면 선택 결과가 달라졌다. 두 경로에서 각각 만든 딕셔너리가 마지막 항목만 남겼다.

## Solution

자동 선택과 명시적 검증은 `installed_watch_runtimes`를 공유한다. 같은 Watch 식별자가 다시 나오면 오류를 반환한다. 최초 검사에서 실패하면 실행기는 복제 전에 종료하고 복제 후 검사에서 실패하면 부팅 전에 종료한다.

## Verification

`python3 -B -m unittest scripts.tests.test_watch_simulator_preflight scripts.tests.test_unit_test_runner`의 67개 테스트를 통과했다. 중복 순서 2가지와 목적지 지정 방식 4가지를 조합한 회귀 테스트는 수정 전 8건 모두 실패했다. 모의 실행기에서 자동 및 명시적 지정의 정상 입력은 복제, 부팅, 테스트를 순서대로 호출했고 중복 입력은 세 호출 모두 없었다.

## Prevention

식별자 중복은 버전 비교 전에 검사한다. 서로 다른 식별자가 27.0과 27.0.0을 나타낼 때는 기존 숫자 버전 비교와 최신 기기 모호성 규칙을 적용한다. 다른 플랫폼의 중복도 별도로 검증한다.
