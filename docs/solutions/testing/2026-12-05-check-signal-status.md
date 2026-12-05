---
tags: [codex-check, verification, receipt, subprocess, signal, exit-status]
category: testing
date: 2026-12-05
status: implemented
severity: minor
related_files:
  - scripts/codex-check.py
  - scripts/tests/test-codex-check.py
related_solutions:
  - docs/solutions/testing/2026-12-04-deadline-signal-status.md
---

# 검증 명령이 신호로 종료될 때의 CLI 반환 값

## 문제

`codex-check.py run`의 자식이 SIGTERM 또는 SIGKILL로 종료되면 호출자는 241 또는 247을 받았다. Python의 [subprocess 반환 값](https://docs.python.org/3.9/library/subprocess.html#subprocess.CompletedProcess.returncode)은 이 경우 각각 -15, -9를 사용한다. 이 음수를 그대로 `sys.exit()`에 넘긴 것이 원인이었다.

## 해결

`scripts/codex-check.py`는 CLI 진입점에서 음수 결과를 `128 + 신호 번호`로 바꿔 143과 137을 반환한다. 실패 영수증에는 원래 자식 결과 -15, -9가 남으며, 로그와 기존 성공 기록의 무효화도 유지된다.

## 예방

아래 계약은 임시 Git 저장소에서 자식이 자신에게 신호를 보내도록 실행한다. 같은 이름으로 먼저 성공 영수증을 만든 뒤 신호 종료를 실행해 CLI 반환 값, 현재 실패 영수증, 로그, 기존 기록 재사용 거부를 함께 확인한다.

```sh
python3 -B scripts/tests/test-codex-check.py CodexCheckTests.test_signaled_child_reports_shell_status_and_keeps_failed_receipt
```

## 교훈

프로세스의 원래 종료 결과는 진단 기록에 두고 변환은 셸 호출자에게 결과를 전달하는 경계에 둔다.
