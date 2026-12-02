---
tags: [codex-pipeline, verification, subprocess, launch-failure, retry]
category: testing
date: 2026-12-03
status: implemented
severity: important
related_files:
  - scripts/codex-pipeline.py
  - scripts/tests/test_codex_pipeline.py
related_solutions:
  - ../architecture/2026-10-05-codex-context-snapshot.md
  - 2026-10-30-audited-prestart-simulator-lock-deferral.md
---

# 검증 명령 시작 실패 후 재시도 근거 보존

## Problem

`codex-pipeline.py run`으로 실행 파일이 없는 명령을 호출하면 검사에 실패한다. 같은 작업공간에 파일을 복구해도 기존 도구는 `older failure lacks content change evidence` 오류로 동일 환경의 재시도를 거부했다.

`subprocess.Popen`의 `OSError`가 공통 종료 처리보다 먼저 바깥 예외 처리로 전달돼, 실패 원인만 저장되고 종료 시점의 작업공간 fingerprint와 로그 hash는 빠졌다. 재시도 검사는 이 fingerprint를 현재 상태와 비교한다.

## Solution

| 파일 | 변경 |
|---|---|
| `scripts/codex-pipeline.py` | 명령 시작 오류를 실패 로그 및 기록에 저장하고 공통 종료 처리에서 실행 후 fingerprint와 로그 hash를 기록한다. |
| `scripts/tests/test_codex_pipeline.py` | 실행 파일 복구 후 재시도와 시작 오류 중 동시 작업공간 변경을 각각 검증한다. |

시작 오류의 종료 상태는 `failed`, 종료 코드는 `null`이다. 기록에는 운영체제 오류를 보존하고, 실행 전후 fingerprint가 다르면 작업공간 변경 사유를 덧붙인다. 실제로 명령을 시작한 시도에만 프로세스 ID가 기록된다.

같은 검사 ID에서 실행 파일을 복구한 후에 원인과 조치, 근거 파일을 갖추면 동일 환경에서 조건부로 재시도할 수 있다. 이전 실패 이력과 로그는 유지된다. 종료 시점 fingerprint가 없는 기존 기록에는 기존 호환 처리가 적용된다.

## Prevention

실행 래퍼를 바꿀 때는 자식 프로세스가 시작되기 전에 실패하는 경로에서도 상태, 로그와 재시도 근거를 확인한다. 작업이 실제로 성공하기 전에 `check`가 거부되는지와, 근거가 같은 재시도를 거부하는지 함께 검증한다.

```sh
python3 -B -m unittest scripts.tests.test_codex_pipeline.PipelineTests.test_launch_failure_can_retry_after_restoring_executable scripts.tests.test_codex_pipeline.PipelineTests.test_launch_error_is_retained_when_worktree_changes
```

## Lessons Learned

명령의 시작 실패도 검증 이력의 한 시도다. 시작 시점과 종료 시점의 작업공간을 각각 기록하면 실행 환경을 그대로 둔 복구를 확인할 수 있다. 파일 변경이 감지되면 원래의 운영체제 오류와 함께 보존해야 진단에 필요한 맥락을 읽을 수 있다.
