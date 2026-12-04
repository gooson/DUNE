---
tags: [xcresulttool, ai-evaluation, json, result-tree]
category: testing
status: implemented
date: 2026-12-05
severity: important
related_files:
  - scripts/lib/verify-ai-evaluation-result.py
  - scripts/tests/test_verify_ai_evaluation_result.py
  - scripts/tests/test_ai_evaluation_runner.py
related_solutions:
  - 2026-12-04-ai-result-freshness.md
  - 2026-12-04-live-ai-result-conflicts.md
---

# 라이브 AI 평가 결과 트리의 구조 검증

## Problem

`xcresulttool`의 합성 내보내기에 두 필수 평가의 `Passed` 기록과 `children: {}`인 노드를 넣었다. Python이 빈 객체를 순회하면서 결과를 추가하지 않아 Bash 평가 명령이 성공했다. 값이 `null`이면 같은 명령에서 Python traceback이 출력됐다.

## Solution

판정기는 `testNodes`와 명시된 `children`을 배열로 확인하고 배열 항목을 객체로 확인한다. 잘못된 위치는 `testNodes[2].children must be an array`처럼 출력한다. 리프에서 `children`을 생략할 수 있으며 빈 테스트 배열은 필수 결과 누락으로 처리한다.

`evaluate-ai-features.sh`는 구조 오류를 종료 코드 2로 보고하고 진단을 위해 이번 실행의 JSON과 번들 경로를 남긴다. 두 필수 평가의 통과 여부는 기존 상태 집합 규칙으로 검증한다.

## Prevention

두 필수 테스트가 통과한 상태에서 형식이 잘못된 이웃 노드를 함께 넣어 오통과를 검출한다. 짧게 잘린 JSON, 잘못된 UTF-8, 빈 배열, 중첩 경로도 확인한다.

```bash
python3 -B -m unittest scripts.tests.test_verify_ai_evaluation_result scripts.tests.test_ai_evaluation_runner
bash scripts/evaluate-ai-features.sh --dry-run --no-regen
```

## Lessons Learned

내보내기 명령 성공, 탐색할 결과 트리의 구조, 필수 테스트 통과는 각각 확인이 필요하다. 설치된 `xcresulttool`의 스키마와 합성 결과로 호스트 판정을 검증했다. 실제 Foundation Models 호출은 별도 라이브 평가에서 확인한다.
