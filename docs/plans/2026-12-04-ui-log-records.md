---
topic: "UI 테스트 로그에서 진단 메시지와 XCTest 기록 구분"
tags: [ui-testing, xctest, log-parser]
category: plan
date: 2026-12-04
status: implemented
confidence: high
related_solutions:
  - docs/solutions/testing/2026-12-03-ui-receipt-skip-evidence.md
related_brainstorms: []
---

# UI 테스트 로그 검증 계획

## 배경

iPhone과 Watch 표준 실행기는 혼합된 xcodebuild 출력을 공통 검증기에 전달한다. 앱 진단 줄의 중간에서 XCTest 성공과 집계 문구를 찾으면 요청 테스트를 실행하지 않고도 검증을 통과할 수 있다. 기준 커밋에서 진단 줄 두 개로 종료 코드 0을 재현했다.

## 접근과 영향 파일

| 파일 | 변경 |
|---|---|
| `scripts/lib/verify-ui-test-log.py` | 들여쓰기를 제거한 줄 시작에서만 성공 기록과 집계를 찾고 상태 단어 경계를 확인한다. |
| `scripts/tests/test_ui_test_runner.py` | iPhone과 Watch의 두 케이스 형식, 집계 및 결과 JSON을 확인한다. |

기존 스트리밍 파서와 정규식을 재사용한다. xcresult 기반으로 실행기 입출력 전체를 교체하면 변경과 검증 범위가 커진다.

## 구현 및 검증

1. 진단 줄만 포함된 로그, 실제 줄과 진단 줄이 섞인 로그를 기존 CLI 테스트에 추가한다.
2. 실제 XCTest 줄의 선행 공백, 시간 표현, skipped 집계와 두 케이스 이름 형식을 유지한다. 실패 진단 탐색은 기존 동작을 유지한다.
3. Python 3.9 검증 계약, 보관된 실제 XCTest 로그 재생, 양쪽 실행기 fixture와 dry-run, 셸 구문, parity, diff를 확인한다.

## 경계와 리스크

- 줄 시작 기준을 추가하므로 들여쓴 XCTest 요약과 두 케이스 형식을 회귀 테스트한다.
- 변경은 로그의 양성 판정에 국한된다. 실행기 명령, 앱 코드, 테스트 시나리오, 기기 경로에는 영향이 없다.
- 이 검증은 접두어가 있는 진단 줄의 부분 일치를 차단한다. 두 출력이 같은 파일에 저장되므로 XCTest 레코드와 동일하게 시작하는 줄의 출처를 인증할 수 없다. 출처 확인에는 구조화된 테스트 결과가 필요하다.
