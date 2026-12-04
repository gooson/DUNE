---
topic: simulator-lock-paths
tags: [git, worktree, simulator-lock]
date: 2026-12-05
category: plan
status: implemented
confidence: high
related_solutions: [2026-09-27-simulator-test-serialization, 2026-11-05-duo-audit-lock-fd-propagation]
related_brainstorms: []
---

# 시뮬레이터 테스트 잠금의 Git 경로 보존

## Context

워크트리 절대 경로에 줄바꿈이 있으면 잠금 CLI가 Git의 세 경로를 출력 줄로 분할하다가 테스트 실행 전에 종료 코드 2를 반환한다. 앞뒤 공백을 제거하는 저장소 공통 디렉터리 조회도 Git 경로를 바꿀 수 있다. iOS 및 Watch 테스트, AI 평가, 워크트리 정리가 잠금 도구를 사용한다.

## Requirements

- 저장소 범위에서 기본 checkout과 linked worktree가 동일한 공용 잠금을 사용한다.
- worktree 범위는 linked worktree를 허용하고 해당 checkout만 직렬화한다.
- 잠금 경로 해시, 디스크 소유권 검사, 상속 descriptor 및 실패 시 종료 계약을 유지한다.

## Approach

Git 경로를 한 번에 하나씩 바이트로 받고 Git이 덧붙인 LF 하나만 제거한다. 경로는 파일시스템 디코딩과 기존 정규화·실재 디렉터리 검증을 거친다. 공용 경로를 포함한 세 값을 한 줄 단위로 나누면 경로 내부의 LF와 출력 구분자를 분간할 수 없다.

## Affected Files

| File | Change Type | Description |
| --- | --- | --- |
| `scripts/lib/simulator-test-lock.py` | 수정 | 잠금 식별에 사용하는 Git 경로 조회 |
| `scripts/tests/test-simulator-test-lock.py` | 수정 | 실제 저장소와 linked worktree, 잠금 상속과 경합 회귀 검증 |
| `docs/solutions/testing/2026-12-05-simulator-lock-paths.md` | 추가 | 재현, 해결책, 검증 기록 |

## Implementation Steps

1. 실제 임시 저장소와 linked worktree에서 wrapper와 descriptor 검증을 호출해 실패를 재현한다.
2. 단일 Git 경로 응답에서 구분자 하나를 제거하고 기존 잠금 경로 계산에 전달한다.
3. 잠금과 linked worktree 정리 계약을 실행하고 변경 파일의 검증 범위를 확인한다.

## Edge Cases and Risks

| Case | Handling |
| --- | --- |
| 경로 가운데나 끝의 LF, 경로 끝 탭 | Git이 붙인 마지막 LF만 제거하고 디스크 경로는 그대로 해시한다. |
| 부모 저장소와 linked checkout 또는 하위 디렉터리 | Git의 checkout 루트와 공용 디렉터리를 계속 사용한다. |
| runner와 정리 도구의 잠금 불일치 | 동일 저장소 경합과 기본 worktree 범위 거부를 기존 계약으로 확인한다. |
| 조회 추가에 따른 지연 | 프로세스 수가 소폭 늘어나는 시작 경로이며 테스트 실행 내 반복 루프에는 영향이 없다. |

## Testing Strategy

- `python3 -B -m unittest scripts.tests.test-simulator-test-lock scripts.tests.test_cleanup_merged_worktrees`로 실제 Git 경로, descriptor 검증, 경합, 정리 소비자를 확인한다.
- iOS·Watch UI 범위 판정과 parity, diff 검사를 수행한다. 잠금 통합은 임시 checkout과 실제 자식 프로세스로 검증한다.
