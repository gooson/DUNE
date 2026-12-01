---
topic: unit CI runner dependency triggers
date: 2026-12-01
category: plan
status: approved
confidence: high
tags: [github-actions, unit-tests, path-filter]
related_solutions:
  - ../solutions/testing/2026-10-30-swift-testing-result-summary.md
  - ../solutions/testing/2026-10-30-branch-core-validation-budget.md
related_brainstorms: []
---

# Unit Tests CI의 실행기 의존 경로 보완

## Context

`origin/main`의 Unit Tests는 격리된 워크트리에서 iOS와 Watch 테스트를 실행한다. 부팅과 명령 제한, 결과 집계, 복제 기기 등록에 사용하는 Python 파일 세 개를 각각 단독으로 수정하면 현재 PR 경로 필터에 일치하지 않는다. 결과 판정이나 기기 등록이 바뀐 변경에서도 해당 PR 검사가 빠질 수 있다.

## Requirements

- 세 런타임 의존 파일 각각을 변경한 PR에서 Unit Tests가 시작될 수 있게 한다.
- 기존 브랜치 필터, matrix, 런타임과 수동 실행 정책을 유지한다.

## Approach

소비 워크플로의 `pull_request.paths`에 파일 경로 세 개를 명시한다. `scripts/**` 패턴은 무관한 변경에 iOS·Watch runner를 배정할 수 있어 범위에서 제외한다.

## Affected Files

| 파일 | 변경 |
| --- | --- |
| `.github/workflows/test-unit.yml` | 명령 deadline, 로그 요약, worktree simulator registry의 literal 경로 추가 |
| `docs/solutions/testing/2026-12-01-unit-ci-runner-paths.md` | 호출부, 재현 및 확인 절차 기록 |

## Implementation Steps

1. 기준 YAML을 읽어 세 파일에 대한 필터 누락을 재현하고 실행기 및 workflow의 호출부와 대조한다.
2. 경로 세 개를 추가하고 수정 YAML을 파싱한다. 각각의 literal 일치, 기존 경로·브랜치·이벤트·matrix 보존을 비교한다.
3. PR의 실제 HEAD와 로컬 검증 tree를 확인한다. 이번 diff는 워크플로와 문서로 구성되므로 기존 `workflow_dispatch`로 해당 HEAD에서 iOS·Watch CI를 실행하고 결과를 확인한다.

## Edge Cases

| 경우 | 처리 |
| --- | --- |
| 각 헬퍼가 단독으로 바뀐 PR | 해당 경로가 개별적으로 필터에 일치하는지 확인 |
| 문서 또는 워크플로만 수정된 PR | 기존 수동 dispatch 정책 유지 |
| 로컬 `--only-testing` 전용 경로 | CI가 selector를 전달하지 않으므로 변경 범위에서 제외 |

## Testing Strategy

YAML 파싱과 기준/최종 이벤트·경로 비교를 핵심 검증으로 사용한다. 배포 전에 최종 커밋을 재검증하고 원격에서는 iOS·Watch matrix 결과를 확인한다. 로컬 앱/XCTest 및 화면 캡처는 워크플로 트리거 변경의 검증 대상에 포함되지 않는다.

## Risks

| 위험 | 완화 |
| --- | --- |
| 무관한 PR에서도 macOS runner 시작 | 파일별 literal 추가, 기존 경로 보존 비교 |
| 수동 dispatch 결과를 자동 PR 트리거로 오해 | 현 PR 기동은 dispatch로 확인하고 세 경로의 미래 트리거는 정적 비교에 기록 |

## Confidence Assessment

세 경로의 호출부와 누락을 저장소에서 직접 확인할 수 있다. 실제 runner 결과는 원격에서 별도로 확인한다.
