---
topic: UI 테스트 계획의 명시적 선택 확인
date: 2026-12-05
tags: [xctestplan, ui-testing, selected-tests, preflight]
category: plan
status: implemented
confidence: high
related_solutions: [2026-12-04-ui-suite-exclusion-preflight.md, 2026-12-04-ui-method-selectors.md]
related_brainstorms: []
---

# UI 테스트 계획의 명시적 선택 확인

## 배경과 요구사항

iOS와 Watch UI 실행기의 `--check-plan` 사전 검사는 `skippedTests`를 읽는다. `selectedTests`로 메서드 하나만 허용한 재현 계획에서 다른 메서드도 부팅 전 검사를 통과했다. 스위트와 메서드 선택자는 요청한 타깃의 포함·제외 규칙을 함께 확인한다. Apple은 테스트 계획에서 타깃과 개별 테스트를 선택하거나 제외할 수 있다고 설명한다. [Apple Xcode 테스트 계획](https://developer.apple.com/documentation/xcode/organizing-tests-to-improve-feedback)

## 접근과 영향 파일

| 파일 | 변경 |
|---|---|
| `scripts/lib/verify-ui-test-log.py` | 기존 Swift 메서드 인덱스와 접두사 판정을 재사용해 계획의 포함·제외 규칙 적용 |
| `scripts/tests/test_ui_test_runner.py` | iOS와 Watch 공용 사전 검사의 성공·실패 및 타깃 격리 계약 추가 |

Xcode 테스트 목록을 별도 실행하는 방법도 있지만 부팅 전 Python 검사가 의존하는 입력에 이미 계획과 테스트 소스가 있다. 기존 도구에서 판정하면 두 호출부와 실행 결과 검증을 그대로 사용할 수 있다.

## 구현과 경계

1. 요청 타깃의 계획 항목만 읽는다. 목록에서 메서드의 선택적 끝 `()`을 제거하고 기존 선택자 비교를 사용한다.
2. 각 후보가 명시적 선택에 해당하며 제외되지 않는지 확인한다. 선택 목록이 없는 계획에서는 기존 스위트·메서드 동작을 유지한다. 명시적으로 비어 있는 선택에는 후보가 없다.
3. 타깃 단위 요청의 기존 범위는 유지한다. 현재 검사는 명시적으로 요청된 스위트·메서드의 사전 검사다.

스위트 일부만 허용, 선택과 제외가 겹침, 다른 타깃의 동명 메서드, 끝 `()`이 생략된 기존 표기를 확인한다. Swift 선언 탐색 범위와 XCTest 실행 인자 및 앱 UI에는 변경이 없다.

## 검증 전략과 리스크

- 공용 호스트 계약에서 구현 전 실패와 구현 후 성공을 확인한다.
- 영향받는 UI 실행기 계약, iOS dry-run, Watch 실행기 fixture, 두 실행기의 Bash 구문, parity와 Git diff를 확인한다. 작업 공간을 바꾸는 실행을 병렬로 시작하지 않는다.
- 기존 계획과 확장 요청을 모두 확인해 유효한 선택을 차단할 위험을 줄인다. 앱 코드·계획 파일·기기 선택이 그대로인 범위이므로 앱 UI와 디자인맵 캡처는 적용되지 않는다.
