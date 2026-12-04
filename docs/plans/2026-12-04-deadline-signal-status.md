---
topic: 실행기 신호 종료 코드
date: 2026-12-04
status: implemented
category: plan
tags: [python, subprocess, exit-status, watchdog]
confidence: high
related_solutions:
  - docs/solutions/testing/2026-12-03-current-simulator-lock-audit-profile.md
related_brainstorms: []
---

# 실행기 신호 종료 코드 구현 계획

## 배경과 요구사항

기준 `32ab5fbb8`에서 `command-deadline.py`로 실행한 자식이 SIGTERM·SIGKILL로 종료하면 셸이 241·247을 받는다. Python `subprocess`의 신호 종료 결과인 음수를 종료 코드로 넘긴 결과다. Bash의 `128 + 신호 번호` 규칙을 적용해 이 두 사례에서 143·137을 반환한다. 자식의 일반 종료 코드와 실행기의 시간 제한·중단·프로세스 정리는 기존 계약을 유지한다. [Python subprocess](https://docs.python.org/3.9/library/subprocess.html#subprocess.Popen.returncode) · [Bash 종료 코드](https://www.gnu.org/software/bash/manual/html_node/Exit-Status.html)

## 구현과 영향 파일

| 파일 | 변경 |
|---|---|
| `scripts/lib/command-deadline.py` | CLI 종료 지점에서 자식의 음수 결과를 셸 종료 코드로 변환 |
| `scripts/tests/test-command-deadline.py` | 자체 신호로 종료하는 프로세스로 직접·중첩 실행을 검사 |
| `scripts/codex-pipeline.py` | 명령/파일 모드와 시작 전 경로를 검토하고 변경된 실행기 묶음의 고정 해시를 추가 |
| `docs/solutions/testing/2026-12-04-deadline-signal-status.md` | 재현·검증과 잠금 감사 호환성 기록 |

두 반환 경로를 각각 변환하면 동일 처리가 반복된다. CLI 경계에서 한 번 변환하면 poll과 wait 결과에 동일하게 적용되고 중첩 실행의 양수 결과도 그대로 전달된다. 잠금 감사의 과거 해시와 출처·로그 검증은 유지한다. TODO #159의 모델 자산과 Duo #1011은 독립 범위다.

## 구현 순서

1. 실제 자식 프로세스로 직접·중첩 실행의 신호 종료 회귀를 재현한다.
2. CLI 종료 지점에 변환을 추가하고 파일 내용과 mode를 대조해 잠금 감사 해시를 등록한다.
3. 관련 계약과 dry-run을 실행하고 확인 방법을 해결책 문서에 기록한다.

## 검증 전략과 경계

- HAL Python 3.9.6에서 실제 자식의 SIGTERM·SIGKILL을 각각 직접·중첩 실행기로 전달한다. 패치 전 241·247을 재현하고 패치 후 143·137을 확인한다.
- 기존 deadline 계약에서 일반 종료, 제한 시간, 중단, 자식 정리, 잠금 FD 전달을 확인한다. 현재/과거/변조된 잠금 출처 계약으로 SHA-256 검증을 확인한다.
- 시스템 Bash로 iOS·Watch unit, iOS UI와 AI 평가 dry-run을 확인하고 Python 파서·셸 구문·parity·diff를 검사한다.
- 로컬 계약은 최대 120초, 무거운 작업은 동시에 하나로 제한한다. 실행 argv·시뮬레이터 준비·앱 동작에 변경이 없어 로컬 Xcode 빌드 및 UI 캡처 범위는 없다. 기존 Unit Tests CI는 실제 PR HEAD에서 확인한다.
