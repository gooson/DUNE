---
tags: [python, jsonl, session-audit, codex, input-validation, attribution]
category: general
date: 2026-12-06
status: implemented
severity: important
related_files: [scripts/audit-agent-sessions.py, scripts/tests/test_audit_agent_sessions.py]
related_solutions: [2026-12-06-session-audit-response-id.md]
---

# 잘못된 하위 에이전트 메타데이터가 포함된 세션 감사

## 문제

Codex 세션 JSONL의 `source.subagent.thread_spawn` 값이 문자열이면 감사 명령이 `AttributeError`로 종료됐다. 역할 판정에서 이 값을 사전으로 사용해 뒤따르는 정상 응답의 사용량도 보고서에서 확인할 수 없었다.

## 해결

역할 판정에서 비어 있지 않은 사전만 중첩 메타데이터로 선택한다. 필드가 없거나 비어 있거나 다른 자료형이면 바깥 `subagent` 사전을 사용한다. 같은 합성 파일로 다시 실행했을 때 CLI는 종료 코드 0과 정상 응답의 7토큰을 반환했다.

## 재발 방지

```sh
python3 -B -m unittest -v scripts.tests.test_audit_agent_sessions
```

CLI 계약에는 문자열, 배열, 숫자, 불리언, null, 빈 객체를 넣는다. 바깥 guardian 역할과 중첩 parent thread가 함께 있는 세션까지 포함해 합계가 subagent 19토큰인지 확인한다. 기존 guardian 회귀는 유효한 중첩 메타데이터에서 guardian으로 집계되는지 확인한다.

## 배운 점

중첩 메타데이터가 바깥 객체 전체를 대체하는 계약은 두 객체에 충돌하는 역할 단서를 넣어야 검증할 수 있다.
