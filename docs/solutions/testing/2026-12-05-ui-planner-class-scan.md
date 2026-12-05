---
tags: [python, ui-test, test-planning, filesystem-reads]
category: testing
status: implemented
date: 2026-12-05
severity: minor
related_files: [scripts/plan-ui-tests.py, scripts/tests/test_plan_ui_tests.py]
related_solutions: [2026-09-27-change-aware-ui-gate.md]
---

# UI 검증 계획에서 필요한 경우에만 테스트 클래스 조회

## Problem

UI 검증 범위 판정기가 `make_plan`을 시작할 때 iOS UI 테스트 소스를 모두 읽었다. 변경이 없거나 문서, 도구, Watch 변경만 들어온 경우에도 같은 조회 비용이 들었다. 클래스 목록을 참조하는 분기는 사전 매핑된 Presentation의 Swift 변경이다.

## Solution

첫 매핑된 Swift 경로에서 `known_classes`를 호출하고 그 결과를 현재 `make_plan` 호출에서 재사용한다. 빈 집합도 조회가 끝난 결과다. 필요한 클래스가 누락되면 양 플랫폼에 대한 기존의 보수적인 검증 판정을 사용한다.

계약 테스트는 클래스 조회가 불필요한 다섯 입력과 빈 조회 결과의 재사용을 확인한다. 같은 체크아웃에서 수정 전후의 파일 읽기를 계측한 결과, 변경 없음·문서·도구·Watch·미매핑 경로는 각각 63회에서 0회로 줄었다. 두 매핑 기능을 함께 넣은 입력은 63회로 한 번 조회했다. 여섯 입력의 계획 객체는 모두 동일했다.

## Prevention

`python3 -B -m unittest scripts.tests.test_plan_ui_tests`로 조회 횟수, 실제 클래스 매핑, 누락 시 전체 검증 판정, Watch 실행기 선택을 확인한다. 같은 계획의 입력 순서와 매핑된 기능 수가 조회 횟수를 늘리지 않아야 한다.

## Lessons Learned

파일 읽기 횟수와 계획 결과를 함께 비교하면, 머신의 파일 캐시와 실행 시간 변동에 의존하지 않고 불필요한 조회를 확인할 수 있다.
