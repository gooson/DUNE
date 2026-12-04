---
tags: [ui-test, git-index, staging, workflow, false-skip]
category: testing
date: 2026-12-04
status: implemented
severity: important
related_files: [scripts/plan-ui-tests.py, scripts/tests/test_plan_ui_tests.py]
related_solutions: [2026-09-27-change-aware-ui-gate.md, ../architecture/2026-10-05-codex-context-snapshot.md]
---

# UI 검증 계획에서 상쇄된 Git 변경 보존

## Problem

화면 변경을 `git add`한 뒤 작업 파일만 기존 내용으로 복원하면 `git status --short`는 해당 파일을 `MM`으로 표시한다. 인덱스에는 앱 변경이 남는다. 기존 계획기는 merge-base와 작업 파일의 차이만 봐서 변경 목록을 비우고 iPhone과 Watch 모두 `skip`을 출력했다. 브랜치에 커밋한 변경을 인덱스에서 되돌린 경우도 같은 문제로 이어졌다.

## Solution

`scripts/plan-ui-tests.py`는 merge-base → HEAD, HEAD → 인덱스, 인덱스 → 작업 파일의 경로를 따로 조회한다. untracked 경로까지 합치고 정렬과 중복 제거를 한다. 모든 diff에서 rename 탐지를 끄므로 이전 경로와 새 경로가 모두 판정에 참여한다.

UI workflow의 선택 전용 예외는 기준·HEAD·인덱스·작업 파일에서 기존 iOS·Watch job의 인식 가능한 단일 행 if/needs를 제외한 전체 워크플로가 일치할 때 적용한다. 해당 단계의 파일을 읽을 수 없거나 다른 부분이 달라지면 full을 권고한다. 비교 범위는 [UI 워크플로 실행 변경](2026-12-04-ui-workflow-job-scope.md)에 정리했다.

## Prevention

- `python3 -B -m unittest scripts.tests.test_plan_ui_tests`에서 스테이징 후 작업 파일 복원, 커밋 후 인덱스 복원, 숨은 workflow 실행 본문 변경을 확인한다.
- CLI 재현에서 `DUNE/Presentation/Root.swift`를 바꿔 스테이징하고 작업 파일만 복원한 뒤 계획을 출력했다. 기준의 빈 변경 목록 및 `skip/skip`은 수정 후 해당 파일과 `full/full`을 반환했다.
- clean checkout에서는 merge-base부터 HEAD까지의 경로가 기존 CI 범위를 결정한다. 범위 계획과 테스트 실행 영수증은 각각 확인한다.

## Lessons Learned

검증 계획이 브랜치와 커밋 전 상태를 모두 다루면 각 Git 상태의 변경이 뒤에서 상쇄되더라도 포함해야 한다. 특정 경로의 게이트 면제는 경로 수집과 같은 상태들을 검사해야 한다.
