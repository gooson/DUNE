---
tags: [ui-gate, git-index, path-encoding, utf-8, json]
date: 2026-12-05
category: testing
status: implemented
severity: important
related_files: [scripts/plan-ui-tests.py, scripts/tests/test_plan_ui_tests.py]
related_solutions: [2026-12-04-ui-plan-index.md]
---

# UI 검증 계획에서 Git 경로 바이트 보존

## Problem

Git 인덱스에 유효한 UTF-8로 해석할 수 없는 경로가 있으면 `plan-ui-tests.py`가 종료 코드 1을 반환했다. Git의 `-z`는 경로를 원래 바이트 그대로 전달한다. 계획기의 UTF-8 엄격 디코딩은 한 경로에서 실패해 전체 검증 계획을 출력하지 못했다.

## Solution

`changed_files()`는 `surrogateescape`로 경로 바이트를 보존한 채 중복 제거와 UI 범위 분류를 수행한다. JSON에는 UTF-8로 해석할 수 없는 바이트만 이스케이프한 `path`를 기록한다. 변환된 행에는 `path_bytes_hex`를 넣어 표시가 같은 일반 경로와 구별한다. `bytes.fromhex(row["path_bytes_hex"])`로 원래 경로를 복원할 수 있다. 일반 UTF-8 경로는 기존과 같은 `path`를 사용한다.

## Prevention

`python3 -B -m unittest scripts.tests.test_plan_ui_tests`를 실행한다. 회귀 테스트는 `git update-index -z --index-info`로 실제 인덱스를 구성한 뒤 CLI를 실행한다. 유효한 UTF-8 JSON, 표시가 같은 경로 두 개의 구분, 한글 경로 유지, iOS와 Watch의 보수적인 범위 판정을 확인한다.

## Lessons Learned

Git 경로의 바이트 보존은 분류와 중복 제거까지 필요하다. JSON의 출력 경계에서 경로를 읽을 수 있게 표시하고, 표시를 바꾼 경우 원래 바이트를 확인할 수 있게 한다.
