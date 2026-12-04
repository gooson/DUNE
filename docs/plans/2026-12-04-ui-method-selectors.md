---
topic: ui-method-selectors
tags: [ui-test, xctest, selector, python]
date: 2026-12-04
category: plan
status: implemented
confidence: high
related_solutions: [docs/solutions/testing/2026-09-27-change-aware-ui-gate.md]
---

# UI 테스트 메서드 선택 사전 검사

## 문제와 목표

iPhone과 Watch 실행기는 `--only-testing`의 메서드 이름을 Swift 파일 전체에서 찾는다. 이 때문에 같은 파일의 다른 클래스에 있는 테스트, iPhone의 `setUpWithError`, Watch의 `openWorkoutMenu`를 받는다. 잘못된 선택을 시뮬레이터 준비 전에 오류로 처리한다.

## Affected Files

| 파일 | 변경 |
|---|---|
| `scripts/lib/verify-ui-test-log.py` | 클래스별 메서드 선언 사전 검사 |
| `scripts/tests/test_ui_test_runner.py` | 양쪽 진입점과 메서드 선언 계약 |
| `docs/solutions/testing/2026-12-04-ui-method-selectors.md` | 재현, 검증, 선언 규칙 기록 |

## Implementation Steps

1. 실제 iOS 소스에서 다른 클래스의 메서드와 설정 메서드를 선택하고, Watch에서 메뉴 헬퍼를 선택한다. 기존 코드가 세 선택을 허용하는지 확인한다.
2. DUNE UI 테스트 소스의 최상위 클래스별로 매개변수가 없고 반환값이 없는 `test` 접두어 인스턴스 메서드를 찾는다. 명시적으로 고른 클래스에는 테스트 메서드가 하나 이상 있어야 한다. 대상과 plan 제외 검사 계약을 유지한다.
3. 잘못된 선택은 실패하고 기존 iOS·Watch 대상, 클래스, 정확한 메서드가 계속 통과하는지 확인한다.

## 테스트 전략과 위험

- iOS dry-run에서 잘못된 선택의 명령 출력이 비어 있는지 확인한다. Watch는 모의 실행기로 부팅과 빌드 전에 실패하는지 확인한다.
- 현재 두 타깃 테스트 소스에서 유효 메서드 목록을 대조한다. 테스트 이름처럼 보이는 매개변수형·타입·값 반환 메서드도 fixture에 넣는다.
- 검사기는 저장소의 Swift 선언 형식을 사용한다. 컴파일 전 검사는 Xcode의 테스트 발견과 런타임 시그니처 검증보다 범위가 좁다. 정확한 런타임 결과는 기존 XCTest 로그 검증이 담당한다.
- 선언을 묶는 사전 검사를 선택했다. Xcode 테스트 열거는 사전 빌드가 필요하므로 잘못된 선택을 저비용으로 차단하려는 목적에 맞지 않는다. [Apple XCTest 메서드 정의](https://developer.apple.com/documentation/xctest/defining-test-cases-and-test-methods)
