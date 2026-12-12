---
topic: "Review snapshot cleanup"
tags: [codex-context, review-snapshot, temporary-files]
date: 2026-12-06
category: plan
status: implemented
confidence: high
related_solutions:
  - docs/solutions/architecture/2026-10-05-codex-context-snapshot.md
related_brainstorms: []
---

# 리뷰 스냅샷 생성 실패 정리

## Context

manifest 쓰기에 실패하면 `codex-context.py snapshot`은 오류를 반환하고 임시 디렉터리에 Git 패치 3개를 남긴다. 임시 Git 저장소에서 manifest 쓰기에 ENOSPC를 주입해 재현했다.

## Requirements

- 생성이 실패하면 해당 실행의 임시 디렉터리를 제거한다.
- 최초 실패 진단과 정상 스냅샷 형식을 유지한다.

## Approach

하나의 전용 임시 디렉터리에 패치와 manifest를 작성한다. 생성 중 실패하면 새 디렉터리를 정리한다.

| 검토한 방법 | 장점 | 단점 | 결정 |
| --- | --- | --- | --- |
| 파일 이동 후 목적지 정리 | 기존 작업 순서를 유지 | 임시 디렉터리 두 곳과 파일 이동 단계가 필요 | 단일 디렉터리 사용 |

## Affected Files

| 파일 | 변경 |
| --- | --- |
| `scripts/codex-context.py` | 생성 중 실패한 스냅샷 정리 |
| `scripts/tests/test_codex_context.py` | manifest와 Git diff 실패 검증 |

## Implementation Steps

1. manifest 쓰기 실패를 재현하고 잔여 파일을 기록한다.
2. 임시 파일 쓰기와 검사에 같은 정리 경계를 적용한다. 성공 경로와 실패 경로를 각각 검증한다.

## Edge Cases

| 조건 | 처리 |
| --- | --- |
| Git diff 중 실패 | 부분적으로 기록된 패치와 디렉터리 제거 |
| 임시 폴더 정리 실패 | 폴더 경로와 정리 오류를 표시하고 최초 오류 전파 |
| 이전 스냅샷 존재 | 새 디렉터리만 제거 |

## Testing Strategy

Python 스냅샷 계약, 실제 CLI의 snapshot 및 check, UI 범위 판정, parity와 diff 검사를 실행한다. 변경은 리뷰 준비 도구에 한정된다.

## Risks

| 위험 | 가능성 | 영향 | 완화 |
| --- | --- | --- | --- |
| 이전 스냅샷 삭제 | 낮음 | 이전 리뷰 파일 유실 | 이번에 생성한 경로만 지우고 기존 파일이 남는지 검사 |

## Confidence Assessment

높음. 기존 기준에서 부분 manifest와 패치가 남는 현상을 재현했다.
