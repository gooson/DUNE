---
tags: [ui-testing, xctest, result-json]
topic: ui-log-preserve
date: 2026-12-06
category: plan
status: implemented
confidence: high
related_solutions:
  - docs/solutions/testing/2026-12-04-ui-log-records.md
related_brainstorms: []
---

# UI 테스트 영수증 생성 시 원본 로그 보존

## 배경과 요구사항

XCTest 로그와 JSON 영수증 경로가 같은 파일을 가리키면 공용 검증기가 원본 로그를 JSON으로 덮어쓴다. 충돌을 발견하면 영수증을 만들기 전에 종료한다. 표준 iOS·Watch 실행기는 기존의 별도 경로에 영수증을 저장한다.

## 영향 파일

| 파일 | 변경 |
| --- | --- |
| `scripts/lib/verify-ui-test-log.py` | 로그 검증 전에 입력·출력 파일의 동일성을 검사한다. |
| `scripts/tests/test_ui_test_runner.py` | 동일 경로, 링크 별칭, 없는 경로, 별도 영수증 계약을 검증한다. |

## 구현 순서

1. 최신 기준에서 동일 경로 덮어쓰기를 재현한다.
2. 기존 파일은 파일 식별자로 비교한다. 파일이 없으면 해석한 경로를 비교한다.
3. CLI에서 충돌을 알리고 원본 또는 링크가 보존되는지 확인한다.

## 검증 범위와 위험

로그 검증·실행기 Python 계약으로 성공과 실패 영수증을 확인한다. 셸 구문, iOS dry-run, Codex·Claude 패리티를 확인한다. 호스트 증거 생성만 바뀌므로 앱 빌드와 기기별 UI는 범위 밖이다.
