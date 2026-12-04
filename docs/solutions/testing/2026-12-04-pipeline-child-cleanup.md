---
tags: [codex-pipeline, subprocess, process-group, verification-receipt, race-condition]
category: testing
date: 2026-12-04
status: implemented
severity: important
related_files: [scripts/codex-pipeline.py, scripts/tests/test_codex_pipeline.py]
related_solutions: [docs/solutions/architecture/2026-10-05-codex-context-snapshot.md]
---

# 잔류 프로세스가 있는 검증의 성공 기록 차단

## 문제

`codex-pipeline.py run`은 직접 실행한 명령의 종료 코드와 실행 전후 fingerprint를 확인한다. 명령이 시작한 자식이 같은 프로세스 그룹에서 계속 실행될 때 부모만 0을 반환하면 성공 기록이 남았다. 기준 커밋에서는 CLI가 성공을 알린 뒤 자식의 파일 쓰기를 관찰했다.

## 해결

부모 명령을 회수한 직후 기존 `group_alive`로 기록된 그룹의 생존 여부를 조회한다. 그룹이 남아 있으면 실제 종료 코드, 실패 사유, `pending_group_exit`를 기록한다. 그룹을 조회할 권한이 없을 때도 종료됐다고 판단하지 않는다.

같은 워크트리에서 새 검증이 시작되면 기존 worktree lock 안에서 대기 중인 그룹을 확인한다. 그룹이 살아 있으면 실행을 거부한다. 사라진 뒤에는 대기 표식만 지우고 이전 실패와 기존 재시도 조건을 유지한다. 종료 코드 0 및 7에 대해 실패 기록, 같은 검증의 재사용 거부, 다음 검증의 차단과 재개를 확인했다.

## 재발 방지

- 검증용 명령이 백그라운드 자식을 시작하면 부모가 자식 종료를 기다리게 한다. 회귀 검사는 `python3 -B -m unittest -v scripts.tests.test_codex_pipeline.PipelineTests.test_completed_command_rejects_active_descendant`로 실행한다.
- 부모를 회수한 뒤에는 그룹 ID 재사용 가능성이 있다. 정상 반환 경로는 생존 여부만 조회한다. 실패 메시지가 표시되면 해당 명령이 시작한 자식의 종료를 확인하고 명령을 수정한다.
- 다른 세션이나 그룹으로 이동한 프로세스는 이 검사 범위 밖이다. 그룹 ID가 재사용된 경우에는 보수적으로 후속 실행이 보류될 수 있다.

## 교훈

검증 명령의 종료 코드와 검증에 사용한 프로세스 그룹의 종료 상태는 각각 확인해야 한다. 종료 신호를 보내는 것만으로 자식이 로그나 작업 파일을 더 이상 쓸 수 없음을 증명할 수 없다.
