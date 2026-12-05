---
topic: UI 테스트 CLI 제외 사전 검사
tags: [ui-testing, xctest, selectors]
date: 2026-12-05
category: plan
status: implemented
confidence: high
related_solutions:
  - docs/solutions/testing/2026-12-05-ui-plan-target-preflight.md
  - docs/solutions/testing/2026-12-03-ui-receipt-skip-evidence.md
related_brainstorms: []
---

# UI 테스트 CLI 제외 사전 검사

## Context

현재 iOS dry-run은 `--skip-testing DUNEUITests`를 주어도 종료 코드 0과 xcodebuild 명령을 출력한다. 두 실행기 모두 CLI 제외 규칙을 xcodebuild와 실행 후 로그 검증기에 전달하지만, 기기 준비보다 앞선 계획 검사에는 전달하지 않는다.

Duo 이슈 #1011은 사용자 영향이 크지만 기기 자세 변경 및 실제 캡처가 필요하다. 별도 워크트리의 Bevel 및 동기화 변경은 이미 작업 중이다. 계획 검사에는 현재 main에서 재현 가능한 결함이 있고 두 실행기의 계약 fixture로 독립 검증할 수 있다.

## Requirements

- 선택 후 실행 가능한 사례가 0개인 CLI 옵션 조합을 기기 조회·프로젝트 재생성 전에 실패 처리한다.
- 전체, 명시, smoke 선택과 계획의 포함·제외 필터를 사용한다. iOS smoke의 기본 제외와 명시적 선택에 의한 취소를 한 곳에서 계산한다.
- 일부 사례가 남는 조합의 실행 argv와 로그 검증 요건을 보존한다.

## Approach

공통 계획 검사에서 기존 Swift 사례와 selector 매칭을 활용한다. 각 실행기가 xcodebuild에 전달하는 제외 인자를 같은 소스에서 계획 검사에도 전달한다. 실행 후에만 검사하면 준비 비용을 피할 수 없고, 셸에서 시험 사례를 재해석하면 Python 검사와 규칙이 중복된다.

## Affected Files

| 파일 | 변경 |
|---|---|
| scripts/lib/verify-ui-test-log.py | 계획 모드에 유효 제외 selector 적용 |
| scripts/test-ui.sh | smoke 기본 제외와 호출자 제외를 사전 검사에 전달 |
| scripts/test-watch-ui.sh | 호출자 제외를 사전 검사에 전달 |
| scripts/tests/test_ui_test_runner.py | 두 실행기의 준비 전 실패와 부분 제외 회귀 검사 |

## Implementation Steps

1. 표준 두 실행기를 가짜 xcrun·xcodebuild fixture로 호출해 전체 제외가 준비 단계까지 도달하는 동작을 재현한다.
2. 기존 계획 검사와 동일한 사례·selector 정보를 이용해 모든 선택이 제거된 경우 실패시킨다.
3. 두 셸 실행기의 인자를 연결하고 iOS smoke 기본 제외를 한 번 결정한다.
4. 계약 테스트, Bash 구문, 실제 iOS dry-run, 범위 판정, parity, diff를 확인한다.

## Edge Cases

| 경우 | 처리 |
|---|---|
| 전체 타깃, suite, method 제외 | 선택 집합이 비면 실패 |
| 일부만 제외하거나 무관한 suite 제외 | 실행 가능한 사례가 있으면 기존 경로 유지 |
| iOS smoke + 명시 선택 | 원래 합집합과 기본 제외 취소 규칙 적용 |
| 계획에서 이미 제외된 사례 | CLI 제외가 계획에서 금지된 사례를 복원하지 않음 |

## Testing Strategy

두 플랫폼 러너, 계획 검사, 로그 검증기의 Python 계약을 호스트에서 한 번에 확인한다. 단일 실행 120초 예산을 사용한다. 표준 iOS dry-run으로 거절 및 부분 제외 argv를 확인한다. 앱 소스, XCTest 본문, 기기 선택 및 설치는 변경 범위에 포함되지 않는다.

## Risks

허용된 dry-run을 잘못 거절하는 위험은 부분 제외, smoke 합집합, 계획 필터, iOS smoke 기본 제외 취소의 회귀 테스트로 확인한다. 제외 인자가 있는 제한 없는 계획은 실행 가능한 Swift 사례를 확인하기 위해 기존 스캐너를 사용한다.
