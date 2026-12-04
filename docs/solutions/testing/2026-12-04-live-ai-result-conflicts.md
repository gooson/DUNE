---
tags: [xcresult, ai-evaluation, duplicate-results, false-positive]
category: testing
date: 2026-12-04
status: implemented
severity: important
related_files:
  - scripts/lib/verify-ai-evaluation-result.py
  - scripts/tests/test_verify_ai_evaluation_result.py
related_solutions:
  - 2026-10-14-foundation-model-feature-evaluations.md
---

# 라이브 AI 평가 결과가 충돌하면 실패 처리

## Problem

건강 데이터 Q&A 또는 운동 템플릿 평가에 `Passed`와 `Failed`가 함께 기록된 합성 xcresult JSON을 검증기에 전달했다. 기존 구현은 테스트 식별자별로 상태 하나만 덮어써서 같은 두 기록도 배열 순서에 따라 종료 코드 0 또는 1을 반환했다. `Passed`와 `Skipped` 조합에서도 같은 문제가 재현됐다.

## Solution

`verify-ai-evaluation-result.py`는 `Test Case` 노드를 순회하며 두 필수 식별자에 대해 관측한 상태를 집합으로 모은다. 각 식별자의 상태 집합이 `{"Passed"}`일 때만 종료 코드 0을 반환한다. 누락된 식별자는 `missing`, 문자열 상태를 확인할 수 없는 기록은 `unknown`으로 처리한다. 실패 시 식별자와 정렬된 상태를 출력한다.

| 결과 | 판정 |
|---|---|
| 두 필수 식별자가 모두 통과, 동일 통과 기록 반복 포함 | 성공 |
| 한 필수 식별자에 통과와 실패 또는 스킵이 혼재 | 배열 순서와 무관하게 실패 |
| 필수 식별자가 없음 | 실패 |

## Prevention

중복 테스트 결과를 처리하는 검증기에서 같은 상태와 충돌 상태를 모두 포함하고 입력 순서를 뒤집어 본다. 기존 전용 실행 명령과 JSON 판정 확인을 다음처럼 나눈다.

```bash
python3 -B -m unittest scripts.tests.test_verify_ai_evaluation_result scripts.tests.test_ai_evaluation_runner
bash scripts/evaluate-ai-features.sh --dry-run --no-regen
```

## Lessons Learned

실행 로그의 성공과 개별 필수 테스트의 결과는 증거가 다르다. 테스트 트리의 정렬 순서로 충돌을 해소하면 실패나 스킵이 가려질 수 있다. 이 회귀는 합성 JSON으로 검증했으며 실제 Foundation Models 품질과 모델 자산 준비 상태는 라이브 실행에서 확인한다.
