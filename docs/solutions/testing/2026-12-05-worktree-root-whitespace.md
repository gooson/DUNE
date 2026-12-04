---
tags: [git, worktree, whitespace, codex, verification]
date: 2026-12-05
category: testing
status: implemented
severity: important
related_files: [scripts/codex-check.py, scripts/codex-pipeline.py, scripts/codex-context.py, scripts/tests/test_codex_pipeline.py]
related_solutions: [docs/solutions/architecture/2026-10-05-codex-context-snapshot.md]
---

# Git 작업공간 경로 끝의 공백 보존

## 문제

디렉터리 이름 끝에 공백·탭·줄바꿈이 있으면 검증 CLI가 작업공간을 잘못 식별했다. `repo_root()`가 `git rev-parse --show-toplevel` 출력 전체에 `strip()`을 적용했기 때문이다. 공백 없는 이름의 형제 저장소가 있으면 그곳에서 검증을 실행하고 성공 로그를 남겼다.

## 해결

`scripts/codex-check.py`의 공유 함수는 Git이 덧붙인 마지막 LF 한 개만 제거한다. `codex-check.py`와 `codex-pipeline.py`는 실제 작업공간의 파일과 기록을 확인하고, `codex-context.py`는 같은 작업공간에서 리뷰 diff를 수집한다.

## 재발 방지

`python3 -B -m unittest scripts.tests.test_codex_pipeline.PipelineTests.test_run_preserves_whitespace_at_end_of_worktree_path`는 공백·탭·줄바꿈으로 끝나는 실제 linked worktree를 확인한다. 하위 디렉터리에서 CLI를 호출해 올바른 파일 내용이 로그에 기록되고 형제 워크트리에 검증 기록이 생기지 않는지 검사한다.

## 배운 점

파일 경로를 전달하는 Git 출력은 명령이 추가한 종료 문자만 제거한다. 이전 실행이 다른 저장소에 기록을 남겼다면 의도한 작업공간에서 새 검증을 실행한다.
