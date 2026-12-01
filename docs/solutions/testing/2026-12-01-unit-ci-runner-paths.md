---
tags: [github-actions, path-filter, unit-tests, test-runner, simulator]
date: 2026-12-01
category: testing
status: implemented
severity: important
related_files:
  - .github/workflows/test-unit.yml
  - scripts/test-unit.sh
  - scripts/lib/simulator-boot.sh
  - scripts/lib/simulator-worktree.sh
related_solutions:
  - 2026-10-30-branch-core-validation-budget.md
---

# Unit Tests CI에 실행기 의존 경로 연결

## Problem

Unit Tests 워크플로의 `pull_request.paths`가 테스트 진입점과 일부 헬퍼만 포함했다. 명령 제한, XCTest 로그 판정, 시뮬레이터 소유권에 사용되는 헬퍼가 각각 단독으로 바뀐 PR은 Unit Tests의 PR 실행 조건을 충족하지 못했다.

## Solution

`.github/workflows/test-unit.yml`의 `pull_request.paths`에 실제 런타임 의존 파일을 추가했다.

| 경로 | CI 호출부 |
| --- | --- |
| `scripts/lib/command-deadline.py` | simulator boot, worktree 관리, 워크플로의 실패 진단 수집 |
| `scripts/lib/test-log-summary.py` | `scripts/test-unit.sh`의 XCTest 결과 판정 |
| `scripts/lib/worktree-simulator-registry.py` | `simulator-worktree.sh`의 복제 기기 등록과 소유권 확인 |

## Prevention

- 실행기나 헬퍼 의존성이 바뀌면 워크플로에서 호출부를 추적하고, 그 파일 하나만 변경한 PR이 기존 브랜치 필터와 경로 필터를 충족하는지 확인한다.
- 파일별 경로를 지정한다. 워크플로만 바뀐 PR은 기존 수동 실행 절차로 해당 브랜치의 iOS·Watch matrix를 확인한다.

## Lessons Learned

워크플로가 직접 호출하는 스크립트와 셸에서 `source`하는 헬퍼가 실행하는 Python 파일을 함께 확인해야 한다. 이번 변경은 기준 YAML과 최종 YAML을 파싱해 세 경로가 각각 포함되는지, 기존 경로 순서와 나머지 workflow 설정이 동일한지 확인했다.
