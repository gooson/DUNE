---
tags: [python, timestamp, fractional-seconds, session-audit, codex, claude]
category: general
date: 2026-12-05
status: implemented
severity: important
related_files: [scripts/audit-agent-sessions.py, scripts/tests/test_audit_agent_sessions.py]
related_solutions: [../testing/2026-10-25-session-audit-and-ui-host-context.md]
---

# 세션 감사에서 소수 초 타임스탬프 보존

## 문제

macOS Python 3.9.6에서 `2026-10-01T00:00:00.1Z` 같은 타임스탬프는 로그에서 시간 누락으로 집계되거나 CLI 조회 경계로 전달할 때 거부됐다. 해당 Python의 `datetime.fromisoformat`은 3자리 또는 6자리 소수 초만 파싱한다. 두 공급자 기록이 담긴 검증용 입력에서 수정 전 0토큰, 수정 후 18토큰이 집계됐다.

## 해결

`scripts/audit-agent-sessions.py`의 `timestamp()`는 표준 파서를 먼저 사용한다. 해당 파서가 소수 초 형식을 거부하면 소수 초를 마이크로초 자릿수에 맞추고 날짜·시각·원래 오프셋을 같은 표준 파서에 전달한다. 6자리보다 긴 입력은 이후 숫자를 버린다. 변환 결과는 UTC이며 조회 시작 시각을 포함하고 끝 시각을 제외한다.

## 재발 방지

```sh
python3 -B -m unittest -v scripts.tests.test_audit_agent_sessions
```

테스트는 실제 CLI에서 Codex의 시작 경계 기록과 Claude의 끝 경계 직전 기록을 집계하고 바깥쪽 기록은 제외하는지 확인한다. 표준 파서가 최초 입력을 거부하도록 만든 단위 테스트는 최신 Python에서도 호환 경로와 정규화 인자를 확인한다. `zstd`가 필요한 기존 압축 파일 테스트는 해당 실행 파일이 있는 환경에서 실행된다.

## 배운 점

동일한 JSONL 입력을 집계하는 도구는 최신 Python의 파싱 결과와 macOS 기본 Python의 결과를 함께 고려해야 한다. 표준 파서에 호환 경로가 가려질 수 있으므로 호환 분기 자체의 계약도 검증한다.
