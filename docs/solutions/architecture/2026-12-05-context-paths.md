---
tags: [codex, git, snapshot, manifest, review]
date: 2026-12-05
category: architecture
status: implemented
severity: minor
related_files: [scripts/codex-context.py, scripts/tests/test_codex_context.py]
related_solutions: [docs/solutions/architecture/2026-10-05-codex-context-snapshot.md]
---

# 리뷰 스냅샷 경로 검증

## 문제

리뷰 스냅샷의 `paths` 또는 `untracked_read_separately`에서 항목이 빠져도 `codex-context.py check`가 `current`를 반환했다. 기존 검증이 워크트리 fingerprint와 패치의 해시만 확인했기 때문이다. 매니페스트를 읽는 리뷰어는 빠진 경로를 확인할 수 없었다.

## 해결

스냅샷 생성과 검증에서 같은 Git 명령으로 파일 목록을 산출한다. 브랜치 diff, staged diff, unstaged diff에 포함된 경로를 합치고, 별도로 추적되지 않는 경로를 수집한다. 두 목록 중 하나라도 Git 결과와 다르면 `check`는 종료 코드 1을 반환한다. 정렬된 목록이 정확한 기존 매니페스트는 계속 사용할 수 있다.

## 재발 방지

- 목록이 잘못됐다는 오류가 나오면 실제 PR base로 `python3 scripts/codex-context.py snapshot --base origin/main`을 실행한다. `check`에 새 디렉터리를 전달해 `current`를 확인한다.
- `python3 -B -m unittest scripts.tests.test_codex_context`에서 정상 스냅샷과 tracked 및 untracked 목록 누락을 확인한다. staged 변경을 작업 파일에서 되돌린 경우도 포함된다.

## 배운 점

패치와 워크트리 상태가 일치하더라도 리뷰어가 읽는 경로 목록이 정확한지는 별도로 확인해야 한다.
