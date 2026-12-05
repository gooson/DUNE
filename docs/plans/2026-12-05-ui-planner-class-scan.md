---
topic: UI 검증 계획의 테스트 클래스 조회 범위
date: 2026-12-05
category: plan
status: implemented
confidence: high
related_solutions:
  - ../solutions/testing/2026-09-27-change-aware-ui-gate.md
related_brainstorms: []
---

# UI 검증 계획의 테스트 클래스 조회 범위

## 배경

UI 범위 판정기는 로컬 검증과 UI 워크플로에서 변경 경로를 분류한다. 기준 코드에서는 변경이 없거나 문서만 변경된 경우에도 iOS UI 테스트 소스 63개를 읽는다. 기존 테스트 클래스 확인은 사전 매핑된 Presentation 기능의 Swift 변경을 판정할 때 필요하다.

## 영향 파일

- `scripts/plan-ui-tests.py`에서 처음 필요한 경로에 도달했을 때 클래스 목록을 읽고 같은 계획에서 재사용한다.
- `scripts/tests/test_plan_ui_tests.py`에서 조회 생략과 두 기능의 조회 공유, 선택 결과를 확인한다.

## 구현과 검증

1. 문서, 도구, 미매핑 Swift, 매핑된 기능의 비Swift 경로에 불필요한 기존 조회를 재현한다.
2. 첫 매핑된 Swift 경로에서 기존 검색 함수를 호출한다. 매핑된 클래스가 없는 경우 양 플랫폼의 보수적인 전체 검증 판정을 유지한다.
3. Python 계약, CLI 판정 결과와 기존 iOS·Watch 실행기의 dry-run, Bash 구문, parity 및 diff를 확인한다.

## 경계와 위험

같은 계획에서 클래스가 하나도 발견되지 않아도 다음 경로가 파일을 다시 읽을 필요는 없다. 다음 계획은 현재 소스에서 클래스 목록을 새로 확인한다. 앱과 UI 실행기는 수정 범위 밖이다.
