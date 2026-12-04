---
topic: 세션 사용량 감사의 소수 초 타임스탬프
tags: [python, session-audit, timestamp, codex, claude]
date: 2026-12-05
category: plan
status: approved
confidence: high
related_solutions: [docs/solutions/testing/2026-10-25-session-audit-and-ui-host-context.md]
related_brainstorms: []
---

# 세션 사용량 감사의 소수 초 타임스탬프

## 배경과 요구사항

macOS 기본 Python 3.9.6의 `datetime.fromisoformat`은 소수 초가 3자리 또는 6자리일 때만 해당 부분을 읽는다. 같은 파서가 Codex·Claude 로그와 CLI 조회 범위에 쓰이므로 다른 자릿수의 타임스탬프를 가진 로그는 집계에서 빠지고 CLI 인자는 거부된다. 타임존이 있는 타임스탬프를 UTC로 변환하고 조회 시작은 포함하며 끝은 제외한다.

## 접근 방식

기존 표준 파서로 먼저 처리하고 소수 초 자릿수 때문에 거부되는 타임스탬프에 호환 처리를 적용한다. 소수 초를 6자리로 맞추고 원래 오프셋을 보존한 채 같은 파서에서 날짜와 시각을 검증한다. 새 Python이나 외부 패키지를 설치하는 방식은 기본 macOS 실행 경로를 직접 복구하지 못한다.

| 파일 | 변경 |
| --- | --- |
| `scripts/audit-agent-sessions.py` | 로그와 CLI가 공유하는 타임스탬프 파서 호환 처리 |
| `scripts/tests/test_audit_agent_sessions.py` | 두 공급자 및 CLI의 실제 조회 구간 회귀 테스트 |

## 구현 순서와 검증

1. Python 3.9.6으로 1·2·4·9자리 입력과 두 공급자 로그의 집계 누락을 확인한다.
2. 소수 초를 마이크로초 단위로 맞춘 뒤 날짜, 시각, 오프셋은 표준 파서로 검사한다.
3. 기존 0·3·6자리, 잘못된 날짜, 타임존 없는 입력 및 조회 시작·끝 경계를 함께 확인한다. 트렁케이션은 `datetime`이 표현할 수 있는 6자리를 따른다.
4. 대상 Python 계약, 실제 CLI fixture, parity, Git diff를 검증한다. 변경 파일의 실행 경로는 로컬 JSONL 감사에 한정된다.

Python 표준 라이브러리의 [3.9 파서 계약](https://docs.python.org/3.9/library/datetime.html#datetime.datetime.fromisoformat)과 [3.11 이후 변경 이력](https://docs.python.org/3/library/datetime.html#datetime.datetime.fromisoformat)을 확인했다.
