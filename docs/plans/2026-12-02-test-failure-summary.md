---
tags: [swift-testing, xctest, ci, test-logs]
topic: test-failure-summary
date: 2026-12-02
category: plan
status: approved
confidence: high
related_solutions:
  - docs/solutions/testing/2026-10-30-swift-testing-result-summary.md
---

# 테스트 실패 요약 개선

## Context

12월 1일 iOS CI 로그에서 Swift Testing은 실패한 기대식과 파일 위치를 출력했다. 공통 요약은 해당 줄을 누락했고, 이름에 `failed`가 있는 시작·통과 이벤트를 실패로 분류했다. iOS·Watch 단위 실행기와 두 UI 실행기가 같은 요약기를 사용한다.

## Requirements

Swift Testing 이슈, XCTest 실패, 빌드·실행 오류를 보존한다. 출력의 종료 상태, 테스트 수, 줄 번호, 중복 제거와 줄 수·길이 제한을 유지한다.

## Approach

Swift Testing의 상태 기호와 실패 메시지 형식을 확인하고 XCTest의 종료 문구를 구분한다. 뒤이은 런타임 오류가 원인을 밀어내는 경우를 대비해 최초 Swift Testing 이슈에 기존 12줄 예산 안에서 한 자리를 둔다. 결과 번들 전용 파싱은 세 실행기의 텍스트 로그 인터페이스와 빌드 단계 실패 처리를 변경하므로 기존 파서를 보완한다.

## Affected Files

| 파일 | 변경 |
|---|---|
| `scripts/lib/test-log-summary.py` | 실패 이벤트 인식과 제한된 요약 |
| `scripts/tests/test_test_log_summary.py` | 실제 출력 형식 및 경계 회귀 테스트 |
| `docs/solutions/testing/2026-12-02-test-failure-summary.md` | 재현 및 예방 기록 |

## Implementation Steps

1. CI 실행 출력을 추출해 실패 위치 누락과 통과 테스트 오분류를 재현한다.
2. 이벤트 필터와 제한된 오류 선택을 수정하고 같은 로그를 다시 확인한다.
3. 도구 계약과 세 실행기의 구문·dry-run을 확인한다.

## Edge Cases

- 통과·시작 이벤트 이름의 `failed` 또는 진단 키워드는 실패 이벤트로 분류하지 않는다.
- 최초 Swift Testing 이슈가 첫 오류 또는 최근 목록에도 있으면 중복을 피한다.
- 컴파일 오류, XCTest 실패, 종료 상태 0의 출력 계약을 유지한다.

## Testing Strategy

`python3 -B -m unittest -v scripts.tests.test_test_log_summary scripts.tests.test_unit_test_runner scripts.tests.test_ui_test_runner`, 세 실행기 `bash -n`, iOS·Watch dry-run, 동일 CI 로그 비교를 실행한다. 앱 화면·시뮬레이터 상태를 변경하는 코드는 범위에 없다.

## Risks

로그 형식이 바뀔 수 있다. 실제 CI 출력과 테스트 데이터로 회귀를 검증하고 기존 오류 패턴과 원본 로그 경로를 유지한다.

## Confidence Assessment

높음. 같은 CI 로그로 두 증상을 재현할 수 있고 실행기 인터페이스 변경이 없다.
