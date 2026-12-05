---
topic: 검증 기록의 JSON 형식 오류 안내
date: 2026-12-05
category: plan
status: implemented
tags: [codex, tooling, verification-receipts]
confidence: high
related_solutions: [docs/solutions/testing/2026-12-05-pipeline-report-receipts.md]
related_brainstorms: []
---

# 검증 기록의 JSON 형식 오류 안내

## 배경

`codex-check.py check`는 JSON 파싱 뒤 바로 필드를 읽는다. 배열이나 null처럼 객체가 아닌 값은 파싱되지만 traceback으로 종료된다. 임시 Git 저장소에서 배열로 재현했다.

## Affected Files

| 경로 | 역할 |
|---|---|
| `scripts/codex-check.py` | JSON 객체 형식 검증 |
| `scripts/tests/test-codex-check.py` | 무효 응답, 기록 보존, 정상 기록 재사용 검증 |

## Implementation Steps

1. `scripts/tests/test-codex-check.py`에 배열, null, 문자열, 숫자와 불리언을 입력하는 회귀 테스트를 추가하고 기준 실패를 확인한다.
2. `scripts/codex-check.py`에서 필드 조회 전에 객체 여부를 검증하고 기존 무효 응답을 사용한다. 포괄적인 예외 포착은 다른 오류의 원인을 숨길 수 있어 파일 형식을 직접 검사한다.
3. CLI 계약, Codex 컨텍스트 계약, parity 및 diff를 확인한다. iOS와 Watch의 UI 범위는 실제 변경 경로로 판정한다.

## 엣지 케이스와 위험

잘린 JSON은 기존 파싱 오류 처리를 따르고 정상 기록은 기존 필드로 계속 읽힌다. 무효 조회는 종료 코드 1과 stderr를 반환하며 파일을 수정하지 않는다. 정상 기록을 복원하면 같은 검증 결과를 재사용할 수 있다. 공용 fingerprint 및 기록 저장 형식은 변경 범위 밖이다.
