---
tags: [codex-check, subprocess, signal, verification]
topic: check-signal-status
date: 2026-12-05
category: plan
status: approved
confidence: high
related_solutions:
  - docs/solutions/testing/2026-12-04-deadline-signal-status.md
related_brainstorms: []
---

# 검증 명령의 신호 종료 코드

## 배경과 요구사항

기존 검증 기록을 위한 `codex-check.py run`이 SIGTERM으로 끝난 자식에 241을 반환했다. 셸 호출자가 사용하는 143으로 전달하고, SIGKILL은 137로 전달한다. 기존 실패 영수증의 원래 자식 결과와 검증 로그를 보존한다.

## 접근과 영향 파일

이미 `command-deadline.py`에서 사용한 변환을 이 도구의 CLI 경계에 적용한다. 영수증에서 변환하면 기록의 의미가 바뀌므로 진입점에서 변환한다.

| 파일 | 변경 |
|---|---|
| `scripts/codex-check.py` | CLI 반환 코드 변환 |
| `scripts/tests/test-codex-check.py` | 자식 신호 종료 회귀 테스트 |
| `docs/solutions/testing/2026-12-05-check-signal-status.md` | 원인과 재현 방법 기록 |

## 구현 순서와 검증

1. 임시 Git 저장소에서 자식이 자신에게 SIGTERM과 SIGKILL을 보내는 두 사례의 기준 실패를 확인한다.
2. CLI에서 음수만 셸 규칙에 맞추고, 영수증의 원래 결과와 로그를 확인한다.
3. 호스트 Python으로 `test-codex-check.py` 계약을 실행하고 parity와 diff를 확인한다.

## 경계와 위험

일반 실패 코드와 성공은 기존 방식으로 전달한다. 명령이 성공한 뒤 파일 변경이 감지된 경우의 종료 1을 유지한다. `codex-pipeline.py`와 `codex-context.py`는 공통 함수를 import하므로 CLI 끝의 변환을 호출하지 않는다. 앱과 UI, 빌드 대상에는 변경이 없다.
