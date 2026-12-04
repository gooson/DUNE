---
tags: [ai-evaluation, xcresult, testing]
topic: Conflicting live AI evaluation results
date: 2026-12-04
category: plan
status: approved
confidence: high
related_solutions:
  - docs/solutions/testing/2026-10-14-foundation-model-feature-evaluations.md
related_brainstorms: []
---

# 라이브 AI 평가 결과가 여러 건일 때의 판정

## Context

라이브 평가 실행기는 xcresult의 JSON에서 건강 데이터 Q&A와 운동 템플릿 두 테스트의 통과를 확인한다. 현재 파서는 같은 테스트 식별자를 만나면 이전 상태를 덮어쓴다. 합성 결과에서 Passed와 Failed가 함께 있을 때 배열 순서를 바꾸면 종료 코드가 0에서 1로 바뀌었다.

## Requirements

- 필수 식별자 둘 모두에 테스트 결과가 있어야 하고, 각각 관측한 상태가 모두 Passed여야 한다.
- 동일 통과 결과의 반복, 관련 없는 테스트, 기존 단일 결과를 처리한다.
- 실패 진단에는 필수 식별자와 관측한 상태를 표시한다.

## Approach

기존 트리 순회 중 필수 식별자별 상태 집합을 수집한다. 상태 집합이 Passed 하나일 때만 해당 테스트가 완결된다. 같은 결과가 반복돼도 집합에는 한 번만 저장한다.

| 대안 | 평가 |
|---|---|
| 가장 먼저 또는 마지막 결과 사용 | 어느 기록이 권위 있는지 입력 순서만으로 결정할 수 없다. |
| 중복 식별자 모두 거부 | 같은 테스트가 여러 번 통과한 결과까지 거부한다. |

## Affected Files

| File | Change Type | Description |
|---|---|---|
| scripts/lib/verify-ai-evaluation-result.py | 수정 | 필수 식별자별 전체 상태 판정 |
| scripts/tests/test_verify_ai_evaluation_result.py | 수정 | 중복 상태와 순서 회귀 |
| docs/solutions/testing/2026-12-04-live-ai-result-conflicts.md | 추가 | 원인, 규칙, 재현 방법 |

## Implementation Steps

1. 기존 파서에서 순서를 뒤집은 충돌과 중복 스킵을 재현하는 계약을 작성한다.
2. 필수 테스트의 상태를 집합으로 모으고 누락과 비통과 상태를 실패로 처리한다.
3. 결과 검증기와 진입점 계약, Bash 구문, 실행기 dry-run, parity 및 diff를 확인한다.

## Edge Cases

| Case | Handling |
|---|---|
| Passed + Failed 또는 Skipped | 순서에 상관없이 실패 |
| Passed + Passed | 통과 가능 |
| 필수 테스트 또는 상태 누락 | 실패, missing 또는 unknown 표시 |
| 관계없는 식별자 실패 | 필수 테스트의 결과 판정에서 제외 |

## Testing Strategy

- macOS 기본 Python으로 기존 결과 검증기 및 실행기 unittest 모듈을 120초 이내에 순차 실행한다.
- 평가 실행기의 Bash 구문과 dry-run에서 기존 suite 및 result bundle 인자를 확인한다.
- 앱 코드와 실행 대상은 동일하므로 모델 실행이나 앱 UI 검증은 이번 도구 검증 범위에 포함되지 않는다.

## Risks

- 재시도와 여러 구성이 섞인 리포트는 해당 필수 테스트의 실패를 한 건이라도 포함하면 실패한다. 정상 모델 환경의 실행 결과는 별도 증거다.
- 결과 구조를 추가로 추정하지 않고 기존 Test Case 계층과 필수 식별자를 유지한다.

## Confidence Assessment

높음. 저장소의 실제 Python CLI로 순서에 따라 달라지는 결과를 재현했고 동일한 진입점에서 회귀를 고정한다.
