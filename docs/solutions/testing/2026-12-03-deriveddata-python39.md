---
tags: [python-3.9, annotations, deriveddata, worktree, cleanup]
category: testing
date: 2026-12-03
status: implemented
severity: important
related_files:
  - scripts/cleanup-worktree-deriveddata.py
  - scripts/cleanup-merged-worktrees.py
  - scripts/tests/test_cleanup_worktree_deriveddata.py
  - scripts/tests/test_cleanup_merged_worktrees.py
related_solutions:
  - docs/solutions/general/2026-10-30-worktree-external-deriveddata-cleanup.md
  - docs/solutions/testing/2026-11-30-python39-test-runners.md
---

# Python 3.9에서 외부 DerivedData 정리 도구 시작 오류

## Problem

HAL 기본 Python 3.9.6에서 `python3 scripts/cleanup-worktree-deriveddata.py --help`가
함수 정의 시점에 `TypeError`를 반환했다. `Cache | None`과 `Path | None` 주석의
런타임 평가가 원인이다. 직접 실행과 `sys.executable`을 사용하는 상위 머지 정리
명령 모두 같은 시작 오류를 겪는다.

## Solution

`scripts/cleanup-worktree-deriveddata.py`에 기존 실행기와 같은
`from __future__ import annotations`를 추가했다. CLI 인자 파싱이 시작되고
기존 `WorkspacePath` 검사, dry run, 격리 삭제, 실패 보고가 그대로 적용된다.

## Validation

```sh
python3 scripts/cleanup-worktree-deriveddata.py --help
python3 -B -m unittest -v \
  scripts.tests.test_cleanup_worktree_deriveddata \
  scripts.tests.test_cleanup_merged_worktrees
```

Python 3.9.6에서 도움말과 정리 계약 32개가 통과했다. 상위 정리 명령의
실제 자식 프로세스도 임시 Git 저장소와 캐시에서 실행했다. 대상 캐시가 제거되고
공용 및 다른 소유자의 캐시는 유지되는지 확인했다.

## Prevention

타입 주석을 바꾼 개발 도구는 실제 사용 중인 기본 Python으로 도움말 또는
dry run을 실행한다. 상위 도구가 같은 인터프리터로 자식 프로세스를 띄우면
그 호출 경로의 계약도 확인한다. 기존 hook 설치 사본의 갱신은 소스 배포와 별개다.

## Lessons Learned

구문 검사가 성공해도 함수 주석의 런타임 평가에서 CLI가 중단될 수 있다.
인자 파싱까지 실제로 들어가는지 확인해야 이 오류를 구분할 수 있다.
