---
tags: [ui-test, testing, selector, receipt]
date: 2026-12-03
category: plan
status: implemented
---

# UI 검증에서 제외된 테스트의 통과 기록 처리

## 문제와 범위

iPhone과 Watch UI 실행기가 공유하는 로그 검증기는 전체 타깃 또는 `--only` 없는 실행에서 대상 타깃의 통과 로그가 하나라도 있으면 이를 실행 근거로 사용한다. 유일한 통과 테스트를 `--skip`으로 지정한 로그에서도 기준 커밋은 성공을 반환했다.

## Affected Files

| 파일 | 변경 |
|---|---|
| `scripts/lib/verify-ui-test-log.py` | 제외 규칙을 적용한 통과 기록을 공통 판정에 사용 |
| `scripts/tests/test_ui_test_runner.py` | iOS와 Watch의 전체 및 기본 실행 회귀를 고정 |
| `docs/solutions/testing/` | 실패 조건과 재현 절차 기록 |

## Implementation Steps

1. CLI fixture에서 제외된 테스트만 통과했을 때 실패 JSON과 종료 코드 1을 기대하도록 추가한다.
2. 기존 selector 매칭으로 제외 목록을 적용한 통과 테스트 집합을 만든다. 전체·기본 실행과 suite/method 검사가 같은 집합을 사용하게 한다.
3. 양쪽 실행기의 계약 테스트와 dry-run, 구문, parity, 변경 범위 판정을 확인한다.

## 검증과 경계 조건

- iOS와 Watch에서 `--only` 생략과 타깃 지정, suite와 method 제외, 제외되지 않은 통과 테스트가 함께 있는 경우를 비교한다.
- XCTest가 보고한 집계와 JSON의 관측 통과 테스트 수는 진단에 사용한다. 기존 명시적 method 제외 규칙과 로그 자체의 오류 판정을 유지한다.
- 실행 명령이나 앱 화면을 바꾸지 않으므로 시뮬레이터 검증 대신 UI 판정기의 CLI 계약과 양쪽 실행기 전달 인자를 확인한다.
