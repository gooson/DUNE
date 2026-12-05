---
tags: [xctestplan, ios, watchos, ui-testing, preflight, json-validation]
category: testing
date: 2026-12-06
status: implemented
severity: important
related_files: [scripts/lib/verify-ui-test-log.py, scripts/tests/test_ui_test_runner.py]
related_solutions: [2026-12-05-ui-plan-selection.md, 2026-12-05-ui-plan-target-preflight.md]
---

# UI 테스트 선택 전 계획 파일 형식 검증

## Problem

`skippedTests`에 문자열이 들어가면 사전 검사기가 각 글자를 별도 선택자로 해석했다. 제외하려던 스위트의 메서드도 사전 검사를 통과할 수 있었다. JSON 최상위가 배열이거나 `testTargets`가 null이면 처리되지 않은 예외가 출력됐다.

## Solution

공용 검사기는 테스트 선택에 앞서 JSON 최상위와 타깃 항목, 요청한 타깃의 포함·제외 목록을 검증한다. 잘못된 입력에는 계획 파일 경로와 필드를 표시하고 종료 코드 1을 반환한다. 제한이 없는 타깃 블록으로 조기 반환하기 전에 모든 일치 블록을 검사한다. `selectedTests`가 없으면 기존 제외 조건을 적용하고, 빈 배열이면 선택하는 테스트가 없다.

## Prevention

계획 파일 파서를 수정할 때 검사기 계약을 실행한다. Fixture는 iOS·Watch의 잘못된 목록, 타깃 구조 오류, 제한 없는 타깃에 이어 잘못된 일치 블록이 오는 경우를 검증한다.

```bash
python3 -B -m unittest -v scripts.tests.test_ui_test_runner.LogVerifierTests
```

## Lessons Learned

JSON 디코딩은 문법을 확인한다. 목록에 포함되는지 판단하거나 전체 선택으로 조기 반환하기 전에 사용하려는 필드의 자료형을 확인한다.
