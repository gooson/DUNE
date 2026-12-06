---
topic: session-audit-spawn-metadata
tags: [codex, session-audit, input-validation, testing]
date: 2026-12-06
category: plan
status: implemented
confidence: high
related_solutions:
  - docs/solutions/general/2026-12-06-session-audit-response-id.md
related_brainstorms: []
---

# 세션 감사의 하위 에이전트 역할 메타데이터 처리

## Context

세션 메타데이터의 `source.subagent.thread_spawn`에 값이 있는 문자열이나 배열이 들어오면 역할 분류가 사전 접근을 시도하면서 감사 CLI가 종료된다. 뒤에 기록된 정상 응답이 있어도 보고서가 생성되지 않는다.

## Requirements

비어 있지 않은 객체는 중첩 메타데이터로 사용한다. 필드가 비어 있거나 객체가 아니면 바깥 `subagent` 객체를 사용한다. 기존 agent path, parent thread, thread source에 따른 역할 판정과 사용량 집계 형식을 유지한다.

## Approach

중첩 객체를 선택하는 지점에서 자료형을 검사한다. 감사 전체에서 예외를 처리하면 어떤 입력 필드가 잘못됐는지 구분하기 어려우며 정상 줄까지 놓칠 수 있다.

## Affected Files

| 파일 | 변경 |
|---|---|
| `scripts/audit-agent-sessions.py` | 역할 메타데이터의 객체 선택 검사 |
| `scripts/tests/test_audit_agent_sessions.py` | 정상·잘못된 중첩 필드를 섞은 CLI 회귀 |
| `docs/solutions/general/2026-12-06-session-audit-spawn-metadata.md` | 재현과 예방 기록 |

## Implementation Steps

1. 합성 JSONL로 공개 CLI에서 실패를 재현한다.
2. 중첩 필드의 타입을 검사하고 기존 바깥 객체 경로를 유지한다.
3. 여러 세션의 토큰과 역할별 합계로 두 경로를 검증한다.

## Testing Strategy

감사 도구의 Python 계약을 실행한다. CLI에서 정상 응답 집계와 바깥 guardian 정보보다 중첩 parent thread 정보가 우선하는지 확인한다. 변경 범위 계획, parity 및 diff 검사를 실행한다.

## Edge Cases and Risks

null, 빈 객체 및 비객체 필드에서도 바깥 객체로 분류한다. 유효한 중첩 객체가 바깥 객체보다 우선하는 동작을 검증한다. 이 파서는 저장된 세션 기록을 읽는다. 앱 또는 시뮬레이터 호출부는 없다.

## Confidence Assessment

합성 로그로 수정 전후 동일한 공개 경로를 확인할 수 있다.
