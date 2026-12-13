---
topic: watch-intake-catalog-extraction
tags: [localization, xcstrings, watchOS, CI]
date: 2026-12-13
category: plan
status: implemented
confidence: high
related_solutions:
  - ../solutions/general/2026-10-29-string-catalog-build-guards.md
  - ../solutions/general/2026-11-15-string-catalog-missing-extraction-variants.md
related_brainstorms: []
---

# Watch 섭취 화면의 문자열 추출 안정화

## 배경과 요구사항

- 수분 기록 접근성 키의 미관리 `%@` 항목 두 개 때문에 실패했다. 원격 main 기준 `04ae73575`에 수정 `6cc34d184`가 포함돼 있다. [실행 49020424739](https://github.com/gooson/DUNE/actions/runs/49020424739)
- 두 실행은 심박수 예비량 안내의 리터럴 퍼센트 검사에 걸렸다. 같은 main에 수정 `60647d9c8`가 포함돼 있다. [실행 49025444440](https://github.com/gooson/DUNE/actions/runs/49025444440), [실행 49026793225](https://github.com/gooson/DUNE/actions/runs/49026793225)
- 현재 main에서 동일한 CI 검사 중 수동 관리 검사만 선별 재현했다. Watch 커피 화면에서 자동 추출된 빈 `%@` 항목 다섯 개가 검출됐다. 실제 추출기가 다섯 항목 모두를 생성하며 카탈로그에는 번역이 포함된 `%lld` 항목도 있다.
- Watch 정수 보간의 추출 결과를 기존 번역 키에 맞추고 iOS 빌드의 문자열 검증 게이트를 복구한다.

## 영향 파일

| 파일 | 변경 |
|---|---|
| `DUNEWatch/Views/WatchIntakeView.swift` | 컵 수, 잔당 카페인, 기록 확인의 음료량 정수 보간에 `%lld` 지정 |
| `DUNEWatch/Resources/Localizable.xcstrings` | 빈 `%@` 항목 다섯 개 제거 |
| `scripts/tests/test_format_xcstrings.py` | 실제 추출 결과를 검사하는 기존 정수 라벨 회귀 테스트에 Watch 섭취 사례 포함 |

## 구현 단계

1. iPhone 수분 접근성 라벨에서 쓰는 명시적 숫자 보간을 Watch의 다섯 표현에 적용한다. 정수, 반 잔, 수분으로 합산하는 경우와 일반 음료량을 모두 확인한다.
2. Watch 카탈로그에서 빈 중복 항목 다섯 개를 제거하고 formatter를 실행한다. 제거 전후의 나머지 키와 번역 값이 동일한지 검사한다.
3. 문자열 검증 테스트와 Watch가 포함된 빌드를 확인한다. PR의 변경 커밋에서 카탈로그 검증 단계와 전체 빌드 결과를 확인한다.

## 위험과 검증

- 카탈로그에서 빈 항목만 지우면 다시 추출된다. `extractLocStrings` 결과에서 정확한 정수 키는 존재하고 중복 키는 없는지 검사한다.
- 숫자 형식과 번역 선택이 달라질 수 있으므로 Swift 컴파일러 추출과 기존 번역의 일치 여부를 확인한다.
- UI 범위는 SwiftUI 보간 결과와 기존 번역 리소스의 동등성을 확인해 결정한다. 분기와 문구는 그대로 유지한다.
