---
tags: [deriveddata, worktree, cleanup, recovery, partial-delete]
category: general
date: 2026-12-04
status: implemented
severity: important
related_files:
  - scripts/cleanup-worktree-deriveddata.py
  - scripts/tests/test_cleanup_worktree_deriveddata.py
related_solutions:
  - docs/solutions/general/2026-10-30-worktree-external-deriveddata-cleanup.md
---

# 외부 DerivedData 재시도에서 남은 복구 상태 확인

## Problem

격리한 DerivedData를 지우다가 실패하면 정리 스크립트가 복구 폴더를 보존한다. 기존 재시도는 일반 캐시의 직속 `info.plist`만 확인했으므로 격리 폴더를 지나쳐 성공했다. Ship 및 수동 머지 워크트리 정리에서는 이 성공값으로 워크트리를 제거할 수 있었다.

## Solution

새 격리 폴더 이름에 정규화된 워크트리 경로의 해시를 포함한다. 대상 워크트리의 폴더가 남으면 다음 조회와 apply는 `Recovery required` 경로를 출력하고 1을 반환한다. 기존 이름은 `cache/info.plist`로 같은 워크트리의 소유를 확인한다. 오래된 폴더의 메타데이터가 없으면 소유 확인을 할 수 없으므로 폴더를 보존한다.

다른 워크트리의 복구 폴더는 보존하면서 해당 캐시 부모를 계속 사용할 수 있다. 복구 폴더나 그 하위 경로를 사용자 지정 캐시 부모로 전달해도 자동 삭제가 시작되지 않는다.

## Prevention

- `Recovery required`가 나오면 표시된 폴더와 첫 삭제 실패 로그의 원래 경로를 확인한다. 수동 복구를 마친 뒤 같은 워크트리로 dry run을 다시 확인한다.
- 삭제 실패 테스트에 두 번째 호출을 포함한다. 임시 폴더를 그대로 둔 상태에서 소유 워크트리의 종료 코드, 다른 워크트리의 정상 정리, 기존 형식 경로를 확인한다.

## Validation

```sh
python3 -B -m unittest -v scripts.tests.test_cleanup_worktree_deriveddata scripts.tests.test_cleanup_merged_worktrees
```

임시 저장소와 캐시에서 34개 계약을 통과했다. 부분 삭제는 격리된 캐시에서 `info.plist`를 제거한 직후 오류를 발생시키는 fixture로 확인했다.

## Lessons Learned

정리 중 메타데이터가 삭제될 수 있다. 재시도가 복구 대상을 식별하는 정보는 삭제 대상의 바깥에 남겨야 한다.
