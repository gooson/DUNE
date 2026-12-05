---
tags: [xcodebuild, test-log, diagnostics, python, stderr]
category: testing
date: 2026-12-06
status: implemented
severity: minor
related_files:
  - scripts/lib/test-log-summary.py
  - scripts/tests/test_test_log_summary.py
related_solutions:
  - docs/solutions/testing/2026-12-02-test-failure-summary.md
---

# 테스트 요약에서 로그 읽기 오류 표시

## Problem

iOS·Watch 단위 및 UI 실행기가 사용하는 공용 로그 요약기는 로그가 없거나 읽을 수 없을 때 Python traceback을 출력했다. 파일 입출력 예외가 CLI 경계 밖까지 전파돼 사용자가 traceback의 마지막 줄에서 원인을 찾아야 했다.

## Solution

`scripts/lib/test-log-summary.py`의 CLI가 요약 중 발생한 `OSError`를 처리한다. 요약 대상, 경로, OS 오류를 stderr에 한 줄로 출력하고 1을 반환한다. 기존 Bash 호출부는 xcodebuild 실패 코드를 전달하며, xcodebuild가 성공했어도 확인할 로그가 없으면 실패로 판단한다.

## Prevention

`python3 -B -m unittest scripts.tests.test_test_log_summary`로 없는 파일과 디렉터리 입력에서 stdout이 비고 stderr와 종료 코드에 진단이 남는지 검증한다. 실행기를 수정할 때는 원래 xcodebuild 실패 코드 전달도 함께 검증한다.

## Lessons Learned

테스트 로그를 사용하는 도구는 파일 읽기 실패를 자체 CLI 경계에서 처리하면 호출부가 실패 상태를 보존하면서 원인을 바로 출력할 수 있다.
