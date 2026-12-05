---
tags: [deriveddata, git, worktree, path, newline, python-3.9]
category: testing
date: 2026-12-05
status: implemented
severity: minor
related_files:
  - scripts/cleanup-worktree-deriveddata.py
  - scripts/tests/test_cleanup_worktree_deriveddata.py
related_solutions:
  - docs/solutions/testing/2026-12-03-deriveddata-python39.md
  - docs/solutions/general/2026-12-04-deriveddata-cleanup-recovery.md
---

# 줄바꿈이 있는 Git 경로의 DerivedData 정리

## Problem

정리기가 Git 루트와 관리 디렉터리를 한 번에 조회하고 줄 단위로 나눴다.
경로에 줄바꿈이 포함된 연결 워크트리는 유효한 루트여도 사전 검사를 통과하지
못했다. 같은 형태의 기본 체크아웃도 전용 보호 메시지에 도달하지 못했다.

## Solution

`scripts/cleanup-worktree-deriveddata.py`는 Git에 절대 경로를 하나씩 요청한다.
각 바이트 출력에서 Git이 붙인 마지막 LF 하나를 제거한 뒤 파일시스템
인코딩으로 해석한다. 정규화한 최상위 경로를 요청 경로와 비교하고, Git 관리
디렉터리와 공용 디렉터리가 같으면 기존 기본 체크아웃 보호를 적용한다.

## Prevention

Git에서 경로 하나를 읽을 때는 명령의 출력 구분자만 제거한다. 경로 검증
fixture에는 경로 끝의 CR과 LF를 포함한다. CRLF가 있는 `WorkspacePath`를
그대로 저장하려면 바이너리 plist를 사용한다. XML 파서의 줄바꿈 정규화는
Git 조회와 별개의 동작이다.

## Validation

```sh
python3 -B -m unittest -v scripts.tests.test_cleanup_worktree_deriveddata scripts.tests.test_cleanup_merged_worktrees
```

임시 저장소와 캐시에서 두 새 테스트를 포함해 36개 계약이 통과했다. dry run은
연결 워크트리의 캐시 하나를 보고했고, apply는 그 캐시만 삭제했다. 다른
워크트리의 캐시와 기본 체크아웃의 캐시는 모두 유지됐다.

## Lessons Learned

한 명령에서 여러 줄로 받은 경로에는 줄바꿈이 데이터인지 구분자인지 판별할
정보가 없다. 경로를 개별 조회하면 비교 전에 원본을 보존할 수 있다.
