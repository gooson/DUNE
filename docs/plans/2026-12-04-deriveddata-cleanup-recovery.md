---
topic: deriveddata-cleanup-recovery
tags: [deriveddata, worktree, cleanup, recovery]
date: 2026-12-04
category: plan
status: approved
confidence: high
related_solutions: [2026-10-30-worktree-external-deriveddata-cleanup, 2026-12-03-deriveddata-python39]
related_brainstorms: []
---

# DerivedData 정리 재시도에서 복구 상태 유지

## 배경과 요구사항

캐시 삭제가 실패하면 외부 DerivedData 정리기는 같은 부모의 임시 폴더에 잔여 데이터를 보존하고 실패를 반환한다. 다음 실행은 바깥 임시 폴더의 `info.plist`만 확인해 종료 코드 0으로 끝난다. Ship과 머지 워크트리 정리기는 이 결과를 받아 워크트리 제거를 진행할 수 있다.

## 접근

새 임시 폴더 이름에 정규화된 워크트리 경로의 해시를 넣는다. 캐시 메타데이터를 잃어도 해당 워크트리의 다음 스캔에서 복구 경로와 실패를 반환한다. 기존 이름에서는 내부 `cache/info.plist`로 소유를 확인한다. 스캔에 해당 워크트리의 복구 경로가 있으면 삭제를 보류한다. 공유 부모의 다른 워크트리는 계속 독립적으로 정리할 수 있다.

## 영향 파일

| 파일 | 변경 |
|---|---|
| `scripts/cleanup-worktree-deriveddata.py` | 임시 이름과 복구 상태 스캔 |
| `scripts/tests/test_cleanup_worktree_deriveddata.py` | 실패 후 재시도 및 소유 경계 계약 |

## 구현과 검증

1. 임시 Git 워크트리에서 부분 삭제, 이전 이름의 복구 폴더와 공유 부모를 재현한다.
2. 명시적 복구 상태를 추가하고 기존 CLI 및 캐시 소유권 판정을 재사용한다.
3. 정리 도구와 머지 워크트리 정리 계약, parity, Git diff를 검증한다. 앱 빌드·UI 및 실제 사용자 캐시의 삭제는 검증 범위 밖이다.

## 경계 조건

- dry run과 apply에 같은 복구 경로를 표시하고 실패를 반환한다.
- 다른 워크트리의 복구 경로를 보존하며 소유권 확인에는 링크를 따라가지 않는다.
- 메타데이터를 이미 잃은 이전 이름은 소유자를 확인할 수 있어야 정리를 차단한다. 소유 미확인 경로는 보존한다.
