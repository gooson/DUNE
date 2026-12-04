---
topic: ui-plan-index
tags: [ui-test, git-index, codex, python]
date: 2026-12-04
category: plan
status: implemented
confidence: high
related_solutions: [docs/solutions/testing/2026-09-27-change-aware-ui-gate.md]
---

# UI 검증 계획의 Git 상태 누락 수정

## 문제와 목표

화면 변경을 스테이징한 뒤 작업 파일을 기준 버전으로 되돌리면 Git 상태는 `MM`이다. 다음 커밋에 앱 변경이 남지만 계획기는 최종 파일만 비교해 변경 없음과 양쪽 플랫폼 `skip`을 출력한다.

## Affected Files

| 파일 | 변경 |
|---|---|
| `scripts/plan-ui-tests.py` | Git 상태 전이별 경로와 workflow 실행 본문 검사 |
| `scripts/tests/test_plan_ui_tests.py` | 서로 상쇄된 앱과 workflow 변경 회귀 fixture |
| `docs/solutions/testing/2026-12-04-ui-plan-index.md` | 재현·검증·예방 근거 |

## Implementation Steps

1. 임시 저장소에서 staged 앱 변경을 작업 파일에서 복원하는 경우와 커밋된 앱 변경을 인덱스에서 복원하는 경우를 고정한다.
2. 기존 `scripts/codex-context.py`처럼 merge-base → HEAD, HEAD → 인덱스, 인덱스 → 작업 파일의 NUL 경로를 합친다. 각 구간의 rename 양쪽 경로, 정렬, 중복 제거, untracked 및 Git 오류 처리를 유지한다.
3. UI workflow 선택 전용 예외는 기준, HEAD, 인덱스, 작업 파일의 실행 본문이 모두 같을 때 적용한다.
4. planner 계약, CLI 재현, shell 구문, dry-run, parity, diff를 검증한다.

## 테스트 전략과 위험

- stage와 작업 파일이 서로 상쇄될 때 더 보수적으로 판정한다. CI의 clean checkout은 merge-base → HEAD를 기존과 같이 조회한다.
- 선택 조건만 수정하면 계속 skip을 적용한다. 가려진 workflow 실행 본문 수정이나 파일 부재·읽기 실패는 full로 분류한다.
- 앱·실행기·workflow 파일 자체에는 변경이 없으므로 Python 계약과 실행기 dry-run을 사용한다.
