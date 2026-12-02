---
tags: [swift-testing, xctest, ci, xcodebuild, result-summary]
category: testing
date: 2026-12-02
status: implemented
severity: important
related_files:
  - scripts/lib/test-log-summary.py
  - scripts/tests/test_test_log_summary.py
related_solutions:
  - docs/solutions/testing/2026-10-30-swift-testing-result-summary.md
---

# 테스트 실패 요약에 Swift Testing 이슈 위치 보존

## Problem

iOS CI가 종료 코드 65로 실패했을 때 Swift Testing은 기대식과
`ConsistencyDetailViewModelTests.swift:161:9`를 기록했다. 공통 로그 요약에는 이 줄이 빠졌으며,
이름에 `failed`가 포함된 시작·통과 이벤트가 최근 실패 줄을 채웠다.
기존 정규식이 테스트 이름과 종료 상태를 구분하지 않았고,
Swift Testing의 `recorded an issue` 이벤트가 매칭 대상에서 빠져 있었다.
[재현에 사용한 iOS CI 실행](https://github.com/gooson/DUNE/actions/runs/46542571752)

## Solution

- Swift Testing의 상태 기호로 실패를 판정한다. 일반 이슈와 매개변수 테스트 이슈를 인식하고
  시작·통과·스킵·알려진 이슈를 실패 후보에서 제외한다.
- 최초 실패 줄과 최초 Swift Testing 이슈를 보존하고 나머지는 최근의 서로 다른 진단 줄로 채운다.
  최대 12줄 및 진단 본문 300자 제한, 줄 번호, 원본 로그 링크를 유지한다.
- XCTest 실패 줄과 컴파일·실행 오류를 계속 표시한다. 세 실행기의 인자, 종료 코드, 테스트 개수 판정은 그대로 사용한다.

## Verification

`python3 -B -m unittest -v scripts.tests.test_test_log_summary scripts.tests.test_unit_test_runner scripts.tests.test_ui_test_runner`

이전 CI 실행의 xcodebuild 출력만 추출해 수정 전후에 동일하게 입력했다. 수정 전에는 실패한 기대식이
누락됐고 통과 테스트가 포함됐다. 수정 후에는 파일·줄·기대식이 출력되고 통과 테스트가 제외됐다.
두 요약 모두 종료 코드 65와 보고된 테스트 2,934개를 표시했다.

## Prevention

실패 출력을 바꿀 때는 실제 Swift Testing 로그에서 이슈 위치와 상태 기호를 확인한다. 테스트 이름에
진단 키워드가 있어도 오분류하지 않는지, 뒤에 오류가 많아도 최초 이슈가 남는지,
XCTest와 컴파일 오류가 표시되는지를 기존 계약 테스트로 검증한다.

## Lessons Learned

출력 줄 수를 제한하는 요약에서는 실패 후보를 정확히 식별하고 원인을 설명하는 첫 이벤트를 먼저
확보해야 한다. 테스트 종료 줄과 전체 실행 상태만으로는 실패한 기대식의 위치를 찾기 어렵다.
