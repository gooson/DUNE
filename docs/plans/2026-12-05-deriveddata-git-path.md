---
topic: deriveddata-git-path
tags: [deriveddata, git, worktree, path, newline]
date: 2026-12-05
category: plan
status: implemented
confidence: high
related_solutions:
  - docs/solutions/testing/2026-12-03-deriveddata-python39.md
  - docs/solutions/general/2026-12-04-deriveddata-cleanup-recovery.md
related_brainstorms: []
---

# Implementation Plan: DerivedData Git 경로 판정

## Context

워크트리 종료 절차는 외부 DerivedData 소유권 확인 결과를 사용한다. 현재
정리기는 Git 경로 세 개를 한 번에 받아 줄 단위로 분리한다. Git이 출력한
경로 안에 줄바꿈이 있으면 유효한 워크트리를 루트 확인 단계에서 거부한다.

## Requirements

- 공백, CR과 LF가 들어간 Git 경로를 원래 경로 그대로 비교한다.
- 기본 체크아웃과 워크트리의 하위 디렉터리를 계속 거부한다.
- 소유 캐시의 조회·격리·삭제·복구 정책을 유지한다.

## Approach

시뮬레이터 잠금 실행기의 선례를 따라 Git에 절대 경로를 하나씩 요청하고,
바이트 출력에서 마지막 구분자 LF 하나를 제거한 뒤 파일시스템 인코딩으로 읽는다.
여러 결과를 한 번에 요청하면 경로 안의 구분자와 경로 사이 구분자가 겹친다.
호출 세 번은 명령 시작 시에만 필요하며 캐시 수에 비례하지 않는다.

## Affected Files

| 파일 | 변경 |
|---|---|
| `scripts/cleanup-worktree-deriveddata.py` | Git 워크트리 루트와 관리 디렉터리 판정 |
| `scripts/tests/test_cleanup_worktree_deriveddata.py` | 임시 Git 저장소와 캐시로 정상 및 차단 사례 재현 |
| `docs/solutions/testing/2026-12-05-deriveddata-git-path.md` | 문제와 재실행 절차 기록 |

## Implementation Steps

1. 줄바꿈이 있는 linked worktree에서 CLI dry run과 apply를 재현한다.
2. Git 경로를 개별적으로 읽고 루트와 관리 디렉터리를 비교한다.
3. 기존 외부 DerivedData 및 상위 머지 정리 스크립트 계약을 실행한다.

## Edge Cases and Risks

- 경로 끝의 CR/LF도 보존한다. Git의 LF만 한 번 제거한다.
- 앱 및 실제 개발 캐시와 분리된 테스트에서 소유 캐시만 삭제하는지 확인한다.
- 기본 체크아웃 및 하위 디렉터리를 대상으로 전달했을 때 기존 차단을 확인한다.

## Testing Strategy

HAL 기본 Python으로 DerivedData 및 상위 정리 계약 두 모듈을 실행한다.
CLI 도움말, `git diff --check`, Codex–Claude parity도 확인한다.
