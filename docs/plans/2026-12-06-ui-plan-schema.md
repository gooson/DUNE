---
topic: UI 테스트 계획 입력 형식 검증
date: 2026-12-06
category: plan
tags: [xctestplan, ui-testing, preflight, json-validation]
status: implemented
confidence: high
related_solutions:
  - ../solutions/testing/2026-12-05-ui-plan-selection.md
related_brainstorms: []
---

# UI 테스트 계획 입력 형식 검증

## 배경

iOS와 Watch 실행기는 시뮬레이터 준비 전에 공용 검사기로 계획 파일을 확인한다. JSON 최상위가 배열이면 traceback이 발생한다. `skippedTests`가 문자열이면 글자별로 나뉘어 해당 스위트의 메서드가 사전 검사를 통과할 수 있다.

## 요구사항

검사기가 사용하는 JSON 구조를 검증한다. 형식 오류에는 계획 경로와 필드 위치를 표시한다. 전체 선택으로 조기 반환하기 전에 요청 타깃의 모든 포함·제외 목록을 확인한다. 누락된 선택 목록과 빈 선택 목록은 기존 의미를 유지한다.

## 영향 파일

| 파일 | 변경 |
|------|------|
| `scripts/lib/verify-ui-test-log.py` | 타깃 구조와 포함·제외 목록 검사 |
| `scripts/tests/test_ui_test_runner.py` | CLI 경계의 형식 오류 회귀 검증 |
| `docs/solutions/testing/2026-12-06-ui-plan-schema.md` | 재현 조건과 검증 명령 기록 |

## 구현 순서 및 검증

1. 잘못된 구조와 포함·제외 목록의 fixture를 추가한다. 기준 코드에서 실패를 재현하고, 수정 후 종료 코드 1과 해당 필드의 진단을 검사한다.
2. 선택 로직 앞에 형식 검증을 추가한다. 두 실행기 계약, 저장소 UI 계획, iOS dry-run, Bash 구문과 parity를 확인한다.
3. main 기준으로 UI 범위 판정기를 실행한다. 변경은 CLI 사전 검사와 Python fixture에 한정된다.

## 호환성 및 위험

- 빈 배열과 선택 목록 생략의 기존 의미를 검증한다.
- 정상 타깃 블록이 있어도 같은 타깃의 다른 블록에 잘못된 목록이 있으면 오류를 반환한다.
- 타깃 식별 정보와 검사기가 사용하는 필드의 구조를 확인한다. 저장소의 iOS·Watch 계획으로 정상 입력 호환성을 확인한다.
