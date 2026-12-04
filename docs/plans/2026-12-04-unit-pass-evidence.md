---
topic: 단위 테스트 전건 스킵의 성공 판정 수정
tags: [unit-testing, xctest, skipped-tests, runner]
date: 2026-12-04
category: plan
status: implemented
confidence: high
related_solutions:
  - docs/solutions/testing/2026-10-30-unit-test-selection.md
  - docs/solutions/testing/2026-10-30-swift-testing-result-summary.md
related_brainstorms: []
---

# 단위 테스트 실행기의 통과 기록 검증

## Context

`scripts/test-unit.sh`는 iOS 및 Watch에서 xcodebuild가 0으로 종료되고 양수 실행 건수가 보이면 성공한다. XCTest는 skip을 실행 건수에 포함한다. 기준 커밋에서 `Executed 1 test, with 1 test skipped and 0 failures`가 성공 조건과 일치했다.

## Requirements

- XCTest 요약에서 건너뛴 테스트를 제외하고 한 건 이상이 통과했으며 실패가 0일 때 긍정적인 증거로 인정한다.
- Swift Testing의 기존 단수·복수 suite 성공 형식과 XCTest 0건이 앞에 오는 혼합 로그를 지원한다.
- xcodebuild의 nonzero 종료 코드를 그대로 전달하고 사람이 보는 로그 경로를 제공한다.

## Approach

공유 로그 도구가 요약과 통과 증거를 같은 로그 읽기에서 계산한다. 단위 테스트 실행기가 명시적으로 증거를 요구한다. UI 호출부는 기본 요약 모드를 사용한다.

| 대안 | 장점 | 제한 | 판단 |
|---|---|---|---|
| 셸 grep 확장 | 변경 줄이 적음 | skip 감산과 요약에 문법이 중복됨 | 제외 |
| 기존 Python 요약 재사용 | 로그를 한 번 읽고 수량을 계산 | 단위 테스트용 CLI 옵션이 필요 | 채택 |
| xcresult 사용 | 구조화된 실제 결과 | 실행 명령 및 toolchain 계약이 추가됨 | 현재 범위 밖 |

## Affected Files

| File | Change | Description |
|---|---|---|
| scripts/lib/test-log-summary.py | 수정 | 성공 증거 계산 및 명시적 CLI 옵션 |
| scripts/test-unit.sh | 수정 | 단위 테스트 성공 시 증거를 요구 |
| scripts/tests/test_unit_test_runner.py | 수정 | 양쪽 단위 테스트 플랫폼에서 스킵·혼합 로그 검증 |
| scripts/tests/test_test_log_summary.py | 수정 | 기본 요약 및 선택적 증거 판정 검증 |

## Implementation Steps

1. 모의 xcodebuild를 사용해 iOS·Watch에서 모두 건너뛴 로그가 성공하는 기준 동작을 재현한다.
2. 공용 Python 요약과 unit runner를 연결하고 양쪽 플랫폼의 정상·오류 종료를 확인한다.
3. Python 3.9.6 계약, 셸 구문, 두 플랫폼의 dry-run, UI 범위 판정 및 parity를 기록한다.

## Edge Cases

| 사례 | 예상 |
|---|---|
| XCTest 전건 스킵 또는 0건 | 증거 없음으로 실패 |
| XCTest 일부 스킵, 일부 통과 | 성공 |
| XCTest 0건 다음 Swift Testing 양수 성공 | 성공 |
| 실패 요약 또는 앱 진단 줄의 부분 문구만 있음 | 증거 없음으로 실패 |
| xcodebuild nonzero, 로그가 없거나 요약에 실패 | 원래 종료 코드 보존 |

## Testing Strategy

- 저장소의 단위 실행기 fixture, 공유 요약 및 이 요약을 사용하는 UI 실행기 fixture를 확인한다.
- 앱·프로젝트·실행 인자 변화가 없으므로 시뮬레이터 없이 검증한다.

## Risks

- Swift Testing의 스킵 이벤트가 생략된 텍스트 로그에는 건너뛴 수를 복원할 근거가 없다.
- Swift Testing 요약에는 선택적인 체크 표식이 있다. 단수·복수 suite 및 표식 유무를 fixture에서 확인한다.

## Confidence Assessment

높음. 종료 코드 0과 전건 스킵을 조합한 회귀는 모의 xcodebuild로 결정적으로 검증할 수 있다.

## Implementation Result

- 최초 XCTest 재현 외에, macOS Swift Testing 2403에서도 전건 스킵이 양수 성공 요약으로 출력되는 것을 확인했다. 개별 스킵 이벤트와 집계 건수를 대조하고 console 기호와 SF Symbols 형식을 모두 지원했다.
- Python 3.9.6 계약 84개와 실제 SwiftPM 로그 두 종류의 재생, 셸 구문, iOS·Watch dry-run을 확인했다.
- 실행기만 변경해 실제 DUNE 앱 빌드와 UI 검증은 로컬 범위 밖으로 판정했다.
