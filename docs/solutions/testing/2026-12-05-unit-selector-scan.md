---
tags: [unit-testing, selector, preflight, filesystem, batch-validation]
category: testing
date: 2026-12-05
status: implemented
severity: minor
related_files:
  - scripts/lib/validate-unit-test-selectors.py
  - scripts/tests/test_unit_test_runner.py
related_solutions:
  - 2026-10-30-unit-test-selection.md
---

# 유닛 selector를 여러 개 요청할 때 소스를 한 번 읽기

## 문제

반복된 `--only-testing` 인자는 하나의 Python 프로세스로 전달되지만 검사기가 selector마다 대상의 모든 Swift 파일을 다시 읽었다. HAL에서 iOS selector 네 개를 확인할 때 서로 다른 파일 263개에 대해 `Path.read_text` 호출이 1,052회 발생했다.

## 해결

먼저 대상별로 요청된 suite를 모은다. 대상의 첫 selector를 검사할 때 소스를 한 번 순회하며 관련 메서드를 수집한다. 한 suite가 여러 선언에 있으면 멤버를 합치고, iOS와 Watch의 목록은 따로 유지한다. 입력 순서대로 목록을 조회하므로 처음 잘못된 selector에 대한 진단을 유지한다.

| 파일 | 확인할 동작 |
|---|---|
| `scripts/lib/validate-unit-test-selectors.py` | 각 대상의 요청된 suite만 메서드를 수집 |
| `scripts/tests/test_unit_test_runner.py` | 대상별 파일 읽기 횟수, extension 메서드, 첫 오류의 입력 순서 검증 |

## 검증

- 기존 코드에서 읽기 횟수 회귀 테스트가 실패했다.
- 수정 뒤 동일한 iOS selector 네 개에 대한 파일 읽기는 263회였다.
- Python 3.9.6 유닛 실행기 계약 40개, iOS·Watch dry-run, Bash 구문과 parity 검사에 통과했다.

## 예방

한 명령에 여러 selector가 있으면 대상 트리별 파일 읽기 횟수를 계측한다. 읽기 횟수는 로컬 파일 캐시나 호스트 부하에 영향을 받는 시간 측정보다 반복 스캔 회귀를 직접 확인할 수 있다. CLI로 여러 selector를 전달한 dry-run에서 iOS·Watch별 인자 순서도 확인한다.

## 교훈

대상과 suite에 대한 메서드 목록의 수명은 명령 한 번이면 충분하다. 이를 사용하면 현재 소스의 판정을 유지하면서 반복된 파일 읽기를 없앨 수 있다.
