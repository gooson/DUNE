---
tags: [python, subprocess, command-deadline, exit-status, test-runner]
date: 2026-12-05
category: testing
status: implemented
severity: minor
related_files:
  - scripts/lib/command-deadline.py
  - scripts/tests/test-command-deadline.py
related_solutions:
  - 2026-12-04-deadline-signal-status.md
  - 2026-12-01-unit-ci-runner-paths.md
---

# 공용 시간 제한 실행기의 명령 시작 실패 진단

## Problem

빌드·테스트 스크립트의 공용 실행기에 누락된 실행 파일을 전달하면 stderr에 Python traceback이 남고 종료 상태가 1이었다. `subprocess.Popen`이 자식 명령을 시작하지 못해 던지는 `OSError`를 처리하지 않았기 때문이다. 상위 호출부에서 실행기 문제와 자식 명령 자체의 실패를 구분하기 어려웠다.

## Solution

`scripts/lib/command-deadline.py`는 프로세스가 시작되기 전의 `OSError`에 실행 파일 경로와 OS 진단을 stderr 한 줄로 표시한다. 누락된 실행 파일이나 shebang 인터프리터는 127, 실행 권한·형식 문제는 126, 그 밖의 OS 시작 실패는 1을 반환한다. 자식 명령까지 도달한 실행은 기존의 종료 상태·시그널 전달 및 시간 제한 처리를 따른다.

다음 명령은 임시 디렉터리 아래 없는 실행 파일로 상태 127을 확인한다.

```sh
fixture_dir=$(mktemp -d)
python3 scripts/lib/command-deadline.py --seconds 2 -- "$fixture_dir/missing-runner"
status=$?
rmdir "$fixture_dir"
test "$status" -eq 127
```

## Prevention

- 실행기 수정 시 실제 `Popen`을 호출하는 테스트에서 126·127 및 stderr 한 줄을 확인한다. 누락·권한·형식·shebang 사례를 직접 실행과 중첩 실행 양쪽에서 돌린다.
- 실패 진단에는 실행 파일을 표시하고 자식 명령의 인자는 기록하지 않는다.
- `python3 -B -m unittest scripts.tests.test-command-deadline`으로 정상 종료, 시그널, 시간 제한, 잠금과 시작 실패를 함께 확인한다.

## Lessons Learned

시작 오류는 파일 사전 검사보다 실제 프로세스 시작 경계에서 처리하면 누락된 인터프리터와 실행 불가능한 형식까지 구분할 수 있다. 이 변경은 Python 3.9.6에서 직접·중첩 실행의 기준 실패 8건과 수정 뒤 관련 호스트 계약 146개, 실행기 dry-run으로 검증했다.
