---
topic: session-audit-response-id
tags: [codex, session-audit, input-validation, testing]
date: 2026-12-06
category: plan
status: implemented
confidence: high
related_solutions:
  - docs/solutions/general/2026-12-05-session-audit-timestamps.md
related_brainstorms: []
---

# 세션 사용량 응답 ID 검증 계획

## Context

Codex 응답 ID가 배열이나 객체이면 중복 제거에 사용하는 집합과 딕셔너리에서 TypeError가 발생해 보고서가 생성되지 않는다. 숫자와 불리언도 응답 ID로 들어갈 수 있어 두 값이 동일한 키로 취급될 수 있다.

## Requirements

비어 있지 않은 문자열 ID는 기존 방식대로 집계한다. 누락, 빈 문자열, 문자열 이외 값은 기존 `usage_missing_response_id` 경로를 사용한다. 뒤따르는 정상 응답과 사용 가능한 레거시 카운터를 계속 처리한다.

## Approach

응답별 중복 제거 자료구조를 변경하기 전에 ID 유형을 확인한다. 값을 문자열로 강제 변환하면 원래 문자열 ID와 충돌할 수 있다. TypeError만 처리하면 숫자나 불리언을 허용하게 된다.

## Affected Files

| 파일 | 변경 |
|---|---|
| `scripts/audit-agent-sessions.py` | 응답 ID 유형 확인 |
| `scripts/tests/test_audit_agent_sessions.py` | 혼합 JSONL CLI 회귀 |
| `docs/solutions/general/2026-12-06-session-audit-response-id.md` | 진단 및 예방 문서 |

## Implementation Steps

1. 공개 CLI의 배열 ID 오류를 재현한다.
2. ID 확인을 추가하고 객체, 숫자, 불리언, null, 빈 문자열, 필드 누락의 진단 건수를 검증한다.
3. 정상 응답, 중복 응답, 잘못된 응답과 같은 turn의 레거시 사용량을 확인한다.
4. 검토 및 재현 근거를 해결 문서에 기록한다.

## Testing Strategy

`python3 -B -m unittest -v scripts.tests.test_audit_agent_sessions`, CLI 보고서, UI 범위 판정, parity와 diff를 확인한다. 실제 세션 데이터 대신 합성 JSONL을 사용한다.

## Edge Cases and Risks

같은 turn의 레거시 카운터가 ID를 쓸 수 없는 현대 기록으로 가려지지 않아야 한다. ID 확인은 기존 usage 필드 확인 이후에 수행해 진단 우선순위를 유지한다.

## Confidence Assessment

재현한 분기에서 검증을 완료할 수 있으며 앱 및 시뮬레이터 실행기에 영향이 없다.
