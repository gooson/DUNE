---
tags: [codex, git, merge-base, snapshot, review]
date: 2026-12-05
category: architecture
status: implemented
severity: minor
related_files: [scripts/codex-context.py, scripts/tests/test_codex_context.py]
related_solutions: [docs/solutions/architecture/2026-12-05-context-paths.md]
---

# 리뷰 스냅샷 수집 중 기준 변경 감지

## 문제

다른 Git 작업이 PR 기준 ref를 이동해 공통 조상이 바뀌면, 리뷰 도구가 오래된 공통 조상에서 만든 패치를 성공으로 반환했다. 종료 시 검사하던 워크트리 fingerprint에는 별도 기준 ref의 이동이 반영되지 않았다. 생성 직후 `check`에서 실패할 수 있었다.

## 해결

`scripts/codex-context.py`는 패치 수집 전후에 `git merge-base HEAD <base>` 결과를 비교한다. 공통 조상이 바뀌면 결과 디렉터리를 만들기 전에 오류를 반환한다. 기준 ref가 옮겨져도 공통 조상이 같으면 기존 패치 범위를 그대로 사용할 수 있다. `check`도 같은 공통 조상 계산을 공유한다.

## 재발 방지

- `python3 -B -m unittest scripts.tests.test_codex_context`는 임시 Git 저장소에서 수집 도중 기준 브랜치를 이동시킨다. 공통 조상이 바뀌면 게시가 거부되고, 같으면 스냅샷이 생성되며 `check`에서 `current`를 반환한다.
- `merge base changed during snapshot` 오류가 나오면 실제 PR 기준으로 스냅샷을 다시 수집한다. 결과를 재사용하기 전에는 `check`로 생성 이후의 기준 변경도 확인한다.

## 배운 점

워크트리 내용과 별도로 리뷰 diff의 시작점을 확인해야 수집 중 기준 브랜치 변경을 감지할 수 있다.
