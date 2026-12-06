---
tags: [testing, ui-gate, git, head, race-condition]
date: 2026-12-06
category: testing
status: implemented
severity: important
related_files: [scripts/plan-ui-tests.py, scripts/tests/test_plan_ui_tests.py]
related_solutions: [docs/solutions/architecture/2026-12-06-context-check-race.md]
---

# UI 계획 수집 중 HEAD 이동 감지

## 문제

`plan-ui-tests.py`로 변경 파일을 수집하는 동안 다른 작업이 커밋하면, 계획의 `head`가 새 커밋을 가리킬 수 있었다. 회귀 테스트의 임시 Git 저장소에서는 앱 파일이 새 커밋에 추가됐지만 변경 목록이 비어 있고 iOS와 Watch가 `skip`으로 표시됐다.

## 해결

CLI 시작 시 HEAD를 읽고 merge base, 커밋 diff, 스테이징 diff, workflow의 커밋 버전 조회에 그 커밋 ID를 전달한다. JSON을 출력하기 직전에 HEAD를 다시 읽는다. 값이 다르면 `HEAD changed during planning. Run the planner again.`을 stderr에 출력하고 종료 코드 1을 반환한다. 안정적인 실행은 수집에 사용한 커밋 ID를 `head`에 기록한다.

## 재발 방지

`python3 -B -m unittest scripts.tests.test_plan_ui_tests`로 HEAD가 수집 중 이동하는 경우와 기존 Git 상태별 분류를 확인한다. 회귀 테스트는 변경 목록을 읽은 뒤 임시 Git 저장소에서 앱 파일을 커밋한다. 종료 코드 1, 빈 표준 출력, 재실행 안내를 검사한다.

## 배운 점

계획이 참조하는 커밋을 수집 시작 전에 정하면, 출력에 표시되는 식별자를 커밋 기반 조회와 일치시킬 수 있다. 여기서 검증하는 범위는 시작과 출력 직전에 읽은 HEAD다. 인덱스와 미커밋 파일은 기존 작업 트리 조회를 사용한다.
