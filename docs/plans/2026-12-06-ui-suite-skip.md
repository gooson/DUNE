---
topic: ui-suite-skip
tags: [testing, ui-runner, test-selection]
date: 2026-12-06
category: plan
status: implemented
confidence: high
related_solutions: [2026-12-05-ui-cli-skip-preflight]
related_brainstorms: []
---

# UI 테스트의 필수 스위트 사전 검사

## 맥락

두 스위트를 명시적으로 선택하고 하나를 CLI로 전부 제외하면, 남은 스위트가 있어 사전 검사를 통과한다. 결과 검증은 두 스위트 모두에서 통과 사례를 요구하므로 이 조합은 시뮬레이터를 점유한 뒤 실패한다.

## 요구사항과 접근

기존 계획 검사에서 CLI 제외를 적용한 케이스 집합을 재사용한다. 명시 스위트와 계획에 포함된 smoke 스위트에 실행 가능한 메서드가 하나 이상 있어야 한다. 전체 선택을 비우는 조합의 기존 오류, 일부 smoke 허용 및 메서드 단위 제외는 보존한다. 결과 검증에서 누락된 스위트를 면제하면 사용자의 명시적인 스위트 선택을 충족했는지 증명할 수 없으므로 사전 검사에서 충돌을 보고한다.

## 영향 파일

| 파일 | 변경 |
| --- | --- |
| `scripts/lib/verify-ui-test-log.py` | 공용 계획 검사에서 각 필수 스위트의 CLI 제외 결과를 확인 |
| `scripts/tests/test_ui_test_runner.py` | iOS와 watchOS 실행기의 혼합 선택 및 제외를 대역으로 검증 |

## 구현 단계

1. 두 실행기에서 스위트 또는 마지막 메서드를 제외해도 다른 스위트 때문에 기기 조회로 진행하는 조합을 재현한다.
2. 전체 선택이 유효할 때 각 명시 스위트에 실행 가능한 메서드가 남았는지 검사한다. 오류에 계획과 스위트를 표시한다.
3. 정상 다중 스위트, 명시 메서드 제외, smoke와 전체 제외 계약을 확인한다.

## 테스트 전략과 위험

Python 실행기 계약과 셸 구문, iOS 및 Watch의 실제 계획과 dry-run, 변경 범위와 parity를 검사한다. 저장소의 selector 비교와 기존 계획 유효성 검사를 사용해 unknown selector 진단과 계획의 포함 및 제외 규칙을 보존한다. 변경은 XCTest 시작 전 선택 검사에 한정한다.
