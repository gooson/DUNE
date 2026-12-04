---
topic: 유닛 테스트 selector 사전 검사 일괄 처리
tags: [unit-testing, selector, preflight, filesystem]
date: 2026-12-05
category: plan
status: implemented
confidence: high
related_solutions:
  - ../solutions/testing/2026-10-30-unit-test-selection.md
related_brainstorms: []
---

# 유닛 테스트 selector 사전 검사 일괄 처리

## 배경

`scripts/test-unit.sh`는 요청한 selector를 Python 사전 검사기에 한 번에 전달한다. 기존 검사기는 selector마다 대상의 모든 Swift 파일을 읽었다. 12월 5일 기준 iOS selector 네 개를 확인하는 동안 서로 다른 파일 263개를 총 1,052번 읽었다.

## 요구사항

- 한 명령에서 요청 대상의 소스 트리를 각각 한 번씩 읽는다.
- Swift Testing과 XCTest 판정, 대상 구분, 알 수 없는 suite와 메서드의 진단, dry-run 인자 순서를 유지한다.

## 접근 방법

대상별로 요청된 suite를 모은다. 대상의 첫 selector를 검사할 때 해당 suite의 테스트 메서드를 수집하고, selector를 입력 순서대로 판정한다.

| 대안 | 비용과 판단 |
|---|---|
| 모든 suite의 메서드 색인 | 요청하지 않은 suite까지 파싱한다. |
| 영구 캐시 | 호출 사이에 소스가 수정되면 캐시 무효화가 필요하다. |

## 영향 파일

| 파일 | 변경 |
|---|---|
| `scripts/lib/validate-unit-test-selectors.py` | 요청된 suite의 메서드를 대상별로 수집하고 일괄 판정 |
| `scripts/tests/test_unit_test_runner.py` | 파일 읽기 횟수 및 여러 대상을 함께 요청할 때의 진단 순서 검증 |

## 구현 순서

1. 임시 iOS·Watch 소스 트리를 사용해 읽기 횟수를 확인한다. 대상 사이에 같은 이름의 suite를 두고, iOS suite의 테스트는 본체와 extension 선언에 나눈다.
2. 대상별 정보 수집과 selector 판정을 분리한다. 같은 suite를 여러 번 선택하면 앞에서 수집한 메서드 이름을 다시 사용한다.

## 경계 조건과 위험

- iOS와 Watch에 같은 suite가 있더라도 메서드를 합치지 않는다.
- 한 suite의 여러 선언에서 발견한 메서드를 모두 수집한다.
- 실행 가능한 메서드가 없는 타입은 suite로 판정하지 않는다.
- 처음 실패한 selector를 입력 순서대로 보고한다. 기존 shell 문법 검사는 그대로 사용한다.
- 새 명령에서는 소스를 다시 읽어 호출 사이의 수정 사항을 반영한다.

## 검증

호스트에서 유닛 실행기 Python 계약, 여러 selector를 전달한 iOS·Watch dry-run, Bash 구문, parity와 Git diff를 확인한다. 검사기는 앱 실행 전에 동작하므로 앱 빌드와 시뮬레이터 검증은 적용 범위에서 벗어난다.

## 신뢰도

높음. 기존 shell이 selector 전체를 이미 전달하며 기존 소스 판정식을 메서드 수집에 그대로 사용한다.
