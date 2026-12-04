---
tags: [python, subprocess, signal, exit-status, command-deadline, simulator-lock]
category: testing
date: 2026-12-04
status: implemented
severity: minor
related_files:
  - scripts/lib/command-deadline.py
  - scripts/codex-pipeline.py
  - scripts/tests/test-command-deadline.py
related_solutions:
  - docs/solutions/testing/2026-12-03-current-simulator-lock-audit-profile.md
---

# 시간 제한 실행기의 신호 종료 코드

## 문제

빌드·테스트 실행기에 쓰이는 `command-deadline.py`가 SIGTERM으로 끝난 자식에 241, SIGKILL로 끝난 자식에 247을 반환했다. Python `subprocess`의 음수 신호 결과를 `sys.exit()`에 직접 넘겨 셸에서 기대하는 143, 137과 달랐다. [Python subprocess](https://docs.python.org/3.9/library/subprocess.html#subprocess.Popen.returncode) · [Bash 종료 코드](https://www.gnu.org/software/bash/manual/html_node/Exit-Status.html)

## 해결

- `main()`과 기존 프로세스 정리가 끝난 뒤 CLI가 음수 결과를 `128 + 신호 번호`로 변환한다. 일반 자식 종료 코드, 실행기 시간 제한 124, 실행기 중단 130은 그대로 전달한다. 중첩 실행기는 안쪽에서 변환한 양수 값을 전달한다.
- 잠금 감사에서 승인하는 7개 파일의 내용과 mode를 대조했다. 변경된 실행기 blob `f86da97f5`가 포함된 해시를 `LOCK_SOURCE_PROFILES`에 추가해 현재 실행기에서 시작 전 대기만 검증할 수 있게 유지했다. 기존 해시는 과거 감사에 계속 쓰인다.

## 재현과 예방

아래 계약은 전용 자식이 자신에게 SIGTERM 또는 SIGKILL을 보내고, 바깥 실행기의 반환 코드가 직접·중첩 실행에서 각각 143 또는 137인지 확인한다.

```sh
python3 -B -m unittest -v scripts.tests.test-command-deadline.CommandDeadlineTests.test_reports_child_signal_as_shell_status
```

기준 커밋에서는 이 테스트의 네 하위 사례가 모두 실패했다. 수정 후에는 해당 테스트와 일반 종료·시간 제한·중단·정리, 현재·과거 잠금 감사 및 Watch 실행기 계약을 포함한 15개가 통과했다. 감사 대상 helper를 수정할 때는 승인된 기준과 파일 내용·mode를 비교하고, 실제 시작 전 잠금 fixture에서 출처와 원본 실패 기록을 확인한다.

## 교훈

Python 프로세스 내부의 신호 결과와 셸 종료 코드는 표현 방식이 다르다. CLI 경계에 변환을 두면 poll, wait, 중첩 경로를 같은 계약으로 검증할 수 있다.
