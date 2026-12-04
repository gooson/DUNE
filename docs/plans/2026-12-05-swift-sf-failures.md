---
topic: Swift Testing 실패 로그의 SF Symbols 처리
tags: [swift-testing, test-logs, sf-symbols]
date: 2026-12-05
category: plan
status: implemented
confidence: high
related_solutions:
  - docs/solutions/testing/2026-12-02-test-failure-summary.md
  - docs/solutions/testing/2026-12-05-swift-summary-skips.md
related_brainstorms: []
---

# Swift Testing 실패 로그의 SF Symbols 처리

## 배경

공용 xcodebuild 요약기는 SF Symbols 형식으로 출력된 Swift Testing 실패 실행의 테스트 수를 읽지만, 소스 위치와 기대식이 있는 이슈 줄을 놓친다. 원격 main의 요약기에 두 줄짜리 실패 로그를 입력해 재현했다.

## 요구사항

- 일반 유니코드 기호와 SF Symbols 형식의 실패를 인식하고, 원본 줄과 소스 위치를 표시한다.
- 시작·건너뜀·통과·알려진 이슈·경고에 진단 키워드가 포함돼도 실패 상세에서 제외한다. XCTest 실패, 컴파일 오류, 테스트 집계와 종료 상태도 검증한다.

## 접근 방식

기존 Swift 이벤트 판정기에 두 형식의 기호를 등록하고, 실패 상세 선택 및 길이 제한을 재사용한다. [Swift Testing 기호 정의](https://github.com/swiftlang/swift-testing/blob/main/Sources/Testing/Events/Recorder/Event.Symbol.swift#L69-L88)

| 대안 | 판단 |
|---|---|
| 메시지 문구로 실패 판정 | 표시명과 주석에도 진단 문구가 들어갈 수 있으므로 이벤트 기호를 사용한다. |
| 로그 전체 정규화 | 두 기호 형식을 직접 매칭하고 원본 로그 줄을 출력한다. |

## 영향 파일

| 파일 | 변경 |
|---|---|
| `scripts/lib/test-log-summary.py` | SF Symbols 이벤트의 실패 여부를 판정한다. |
| `scripts/tests/test_test_log_summary.py` | 실제 CLI의 위치 보존과 파서의 비실패 이벤트 필터링을 검증한다. |

## 구현 순서

1. 실패 위치 누락 및 비실패 이벤트 오분류를 Python 계약으로 재현한다.
2. 기존 판정에 SF Symbols 대응 문자와 구분 공백을 추가한다. 집계와 이벤트 판정이 같은 성공·실패 기호 집합을 사용한다.
3. 요약기와 유닛·UI 실행기의 호스트 계약을 실행한다. Bash 구문, dry-run과 parity를 확인한다.

## 경계 조건

- 기호 뒤에 공백이 두 개 있는 로그와 타임스탬프가 붙은 실패 줄
- `error:`가 포함된 테스트명, 건너뜀 사유, 알려진 이슈 또는 경고
- 실패 실행의 집계, 기본 통과 조건, 소스 위치, 상세 출력 제한

## 검증 전략

수정 전 두 회귀 테스트의 단언 6개가 실패했다. 수정 후 요약기, 유닛 실행기, iOS·Watch UI 실행기 계약 112개가 통과했다. iOS·Watch 유닛과 iOS UI dry-run, Bash 구문 및 parity도 확인했다. Watch UI 실행기 인자는 계약 테스트에서 확인했다.

공용 파서는 테스트 종료 뒤에 사용된다. 변경 범위 판정 결과 iOS·Watch 모두 `skip`이다.

## 위험과 대응

너무 넓은 기호 패턴은 컴파일 진단을 숨길 수 있다. 기존 Test·Suite 이벤트 경계를 유지하고 XCTest와 컴파일 오류 계약을 함께 확인한다.

## 신뢰도

높음. 실제 CLI에서 누락을 재현했고 두 형식의 기호를 Swift Testing 소스와 대조했다.
