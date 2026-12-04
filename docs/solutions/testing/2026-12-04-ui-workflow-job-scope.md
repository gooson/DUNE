---
tags: [ui-gate, github-actions, workflow, false-skip, job-outputs]
category: testing
date: 2026-12-04
status: implemented
severity: important
related_files: [scripts/plan-ui-tests.py, scripts/tests/test_plan_ui_tests.py, .github/workflows/test-ui.yml]
related_solutions: [2026-12-04-ui-plan-index.md, 2026-09-27-change-aware-ui-gate.md]
---

# UI 워크플로 실행 변경을 전체 파일에서 확인

## Problem

iOS·Watch job 본문과 전역 env/defaults만 비교하면 범위를 계산하는 job의 출력이나 새 실행 job을 놓친다. 실제 워크플로에서 iOS 출력 참조를 Watch로 바꾼 경우와 새 실행 job을 추가한 경우 모두 기존 계획기가 두 플랫폼에 skip을 반환했다.

## Solution

`scripts/plan-ui-tests.py`는 merge-base, HEAD, 인덱스, 작업 파일에 있는 워크플로 전체를 비교한다. 기존 iOS·Watch job에서 인식한 단일 행의 job 수준 if/needs만 비교에서 제외한다. 단계 수준 조건, 여러 줄 조건, 트리거, 범위 산출 job의 출력과 그 밖의 job은 비교에 포함된다.

## Prevention

- `python3 -B -m unittest scripts.tests.test_plan_ui_tests`를 실행한다. 실제 워크플로 fixture의 범위 출력 변경·신규 job·트리거 수정은 full/full, 기존 단일 행 선택 편집은 skip/skip이어야 한다.
- 인덱스에서만 남은 변경과 커밋에서만 남은 변경도 full/full로 확인한다. 계획의 full은 영향 조사 신호이며 앱 검증 통과 기록은 실제 필요한 실행에서 별도로 수집한다.

## Lessons Learned

실행 게이트의 예외는 제외 가능한 필드부터 정의한다. 알려진 job만 추출하면 나중에 추가한 실행 경로가 검토에서 빠진다.
