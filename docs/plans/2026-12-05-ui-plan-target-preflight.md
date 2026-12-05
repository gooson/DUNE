---
topic: ui-plan-target-preflight
tags: [xctestplan, ios, watchos, ui-testing, preflight]
date: 2026-12-05
category: plan
status: implemented
confidence: high
related_solutions: [2026-12-05-ui-plan-selection, 2026-12-04-ui-suite-exclusion-preflight]
related_brainstorms: []
---

# 전체 타깃 UI 테스트 계획의 사전 검증

## 배경

명시적인 selector 없이 두 UI 실행기를 실행하면 기본 범위는 해당 UI 타깃이다. 전체 타깃 selector는 공용 사전 검사를 통과하며, selector를 생략하면 실행기가 검사를 호출하지 않는다. 이 때문에 대상 타깃이 없거나 모든 테스트가 제외된 계획도 시뮬레이터 준비를 시작할 수 있다.

## 요구사항과 접근

- 두 실행기에서 계획 검사를 항상 호출한다. Smoke 모드에서는 실제 실행의 기본 smoke 선택자 중 하나 이상이 실행 가능한지 확인한다. 명시한 selector는 각각 확인한다. CLI 제외 규칙과 기기 소유권 검사 및 실행 결과 판정은 기존 경로를 따른다.
- 전체 타깃에 해당하는 계획 항목이 있어야 한다. 포함·제외 조건이 있으면 현재 XCTest 메서드 중 실행 가능한 항목이 있어야 한다. 필터 없는 항목은 Swift 소스 스캔 없이 통과한다.
- 타깃 항목별로 포함·제외를 함께 평가한다. 같은 항목에서는 제외 조건이 우선한다.
- 기존 XCTest 메서드 검색과 selector 정규화를 재사용한다. 기기를 준비한 뒤 결과 검증에서 실패하거나 사전 검사에서 Xcode로 테스트를 열거하면 불필요한 실행 비용이 생긴다.

## 영향 파일

| 파일 | 변경 |
| --- | --- |
| `scripts/lib/verify-ui-test-log.py` | 해당 타깃 존재 여부와 전체 타깃의 실행 가능 메서드 확인 |
| `scripts/test-ui.sh`, `scripts/test-watch-ui.sh` | 기본 또는 명시 범위로 장치 조회 앞에서 계획 검사 호출 |
| `scripts/tests/test_ui_test_runner.py` | 기본·명시 타깃, 목록 누락, 빈 선택, 일부 제외 및 실행기 진입 검증 |

## 구현과 검증

1. 임시 계획으로 기본 및 명시 타깃의 거짓 성공을 재현한다.
2. 공용 검사를 보완하고 두 실행기에 연결한다. 포함 목록이 비어 있거나 모든 대상이 제외되면 종료 코드 1을 반환한다.
3. 영향받는 Python 계약, Bash 구문, 기존 계획 9개 재생, iOS dry-run, Codex parity를 검증한다. 두 실행기 fixture에서 빈 계획이 시뮬레이터 조회 전에 실패하는지 확인한다.

## 위험과 경계 조건

필터가 있는 전체 타깃은 기존 명시 스위트와 동일한 XCTest 선언 규칙으로 메서드를 검색한다. 현재 계획을 모두 재생해 정상 계획이 거절되는지 확인한다. 유일한 스위트를 제외한 계획에서 기존 계약이 전체 타깃의 성공을 기대하던 두 사례는 변경된 사전 검사 규칙에 맞춰 실패를 기대한다.
