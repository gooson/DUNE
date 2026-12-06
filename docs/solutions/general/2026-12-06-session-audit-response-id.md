---
tags: [python, jsonl, session-audit, codex, response-id, deduplication]
category: general
date: 2026-12-06
status: implemented
severity: important
related_files: [scripts/audit-agent-sessions.py, scripts/tests/test_audit_agent_sessions.py]
related_solutions: [2026-12-05-session-audit-timestamps.md]
---

# 잘못된 응답 ID가 포함된 세션 감사 기록

## 문제

Codex JSONL 응답의 `response_id`가 배열이나 객체이면 집합 또는 딕셔너리에서 키를 조회할 때 `TypeError`가 발생했다. 감사 명령이 종료되면서 같은 파일의 이후 정상 기록도 보고서에서 확인할 수 없었다.

## 해결

`scripts/audit-agent-sessions.py`는 지원하는 usage 필드 확인 후 비어 있지 않은 문자열 ID만 응답별 중복 제거와 현대 기록의 turn 등록에 사용한다. 다른 ID는 `coverage.usage_missing_response_id`에 집계한다. 같은 turn에 다른 정상 현대 기록이 없다면 기존 레거시 카운터를 계속 사용할 수 있다.

## 재발 방지

```sh
python3 -B -m unittest -v scripts.tests.test_audit_agent_sessions
```

추가한 CLI 테스트는 누락·빈 문자열·null·배열·객체·숫자·불리언 ID 7건을 집계하고, 정상 문자열 응답 두 건을 하나로 계산하며, 같은 turn의 레거시 카운터를 합산해 12토큰을 반환하는지 검사한다. 배열 ID와 정상 응답 7토큰을 담은 별도 합성 입력은 수정 전 종료 코드 1, 수정 후 종료 코드 0과 누락 ID 1건을 반환했다.

## 배운 점

로그의 식별자는 집계용 키로 사용하기 전에 자료형을 확인해야 한다. Python에서 숫자와 불리언은 해시할 수 있지만 값이 같다고 비교될 수 있어, 해시 가능 여부만 확인해도 서로 다른 기록이 같은 키로 합쳐질 수 있다.
