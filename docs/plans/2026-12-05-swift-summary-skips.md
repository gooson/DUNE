---
topic: swift-summary-skips
date: 2026-12-05
category: plan
status: implemented
tags: [swift-testing, test-logs]
confidence: high
related_solutions:
  - docs/solutions/testing/2026-12-04-unit-pass-evidence.md
related_brainstorms: []
---

# Swift Testing 로그의 건너뜀과 취소 표시

## 배경과 요구사항

공용 테스트 요약기는 Swift Testing의 건너뜀과 취소 이벤트를 성공 판정에 사용하지만 요약에 표시하지 않는다. 각 이벤트 수를 마지막으로 집계된 실행의 출력에 표시하고, 단위 테스트의 양수 통과 조건과 실행기 종료 코드 처리는 유지한다.

## 영향 파일과 접근 방식

| 파일 | 변경 |
| --- | --- |
| `scripts/lib/test-log-summary.py` | 기존 Swift 이벤트 인식 결과에서 건너뜀과 취소를 구분해 마지막 요약에 표시 |
| `scripts/tests/test_test_log_summary.py` | 혼합 결과, 전건 취소와 후속 집계 회귀 확인 |

기존 스트리밍 파싱에서 두 이벤트를 센다. 재생 중인 로그에는 결과 번들이 없어도 이 요약을 쓸 수 있다.

## 구현 순서

1. 개별 Swift 테스트의 건너뜀과 취소가 출력에서 누락되는지 계약으로 재현한다.
2. 집계가 끝날 때 두 수를 함께 저장한다. 새 실행의 시작 표시에서도 이전 카운터를 초기화한다.
3. 공용 파서 및 실행기 계약과 실제 SwiftPM 로그 재생으로 확인한다.

## 경계 사례와 위험

- 여러 Swift 집계 및 XCTest가 한 로그에 있으면 출력은 마지막 집계만 반영한다.
- 성공 증거는 기존처럼 건너뜀 및 취소 총합을 제외하고 확인한다.
- 집계 없는 부분 로그나 이벤트가 생략된 로그에서 수를 추정할 수 없다. 관측된 양수만 표시한다.
- 콘솔 포맷이 바뀔 수 있으므로 기존 두 기호 형식과 주석을 계약에 포함한다.

## 검증 전략

공용 파서 계약, iOS·Watch 단위 및 UI 실행기 fixture, 스크립트 구문, Codex–Claude parity와 diff 검사를 실행한다. Phase 1, UI Test, Resolve에서 UI 판정기를 실행한다. Python 요약기만 바뀌므로 이 변경의 앱 화면 게이트는 제외 대상이다.
