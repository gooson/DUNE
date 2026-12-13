---
tags: [watchOS, swiftui, xcstrings, localization, ci, extractLocStrings]
category: general
date: 2026-12-13
severity: important
status: implemented
related_files:
  - DUNEWatch/Views/WatchIntakeView.swift
  - DUNEWatch/Resources/Localizable.xcstrings
  - scripts/tests/test_format_xcstrings.py
related_solutions:
  - 2026-10-29-string-catalog-build-guards.md
  - 2026-11-15-string-catalog-missing-extraction-variants.md
---

# Watch 커피 기록의 정수 문자열 추출 안정화

## Problem

세 CI 실행 모두 `Build iOS`의 `Validate string catalog extraction` 단계에서 실패했다.

| 실행 | 첫 실패 원인 | 시작 시점의 main에 포함된 수정 |
|---|---|---|
| [49020424739](https://github.com/gooson/DUNE/actions/runs/49020424739) | iPhone 수분 기록 접근성 라벨의 비어 있는 `%@` 항목 두 개에 `manual` 상태가 없었다 | `6cc34d184` |
| [49025444440](https://github.com/gooson/DUNE/actions/runs/49025444440), [49026793225](https://github.com/gooson/DUNE/actions/runs/49026793225) | 심박수 예비량 안내의 리터럴 `40%`와 `60%`가 숫자 퍼센트 규칙에 걸렸다 | `60647d9c8` |

원격 main `04ae73575`에서는 위 수정 모두를 확인했다. 해당 커밋에 별도로 들어온 Watch 커피 화면의 빈 자동 추출 키 다섯 개가 같은 CI 단계를 다시 막았다. Watch 카탈로그의 수동 관리 테스트와 formatter 검사에서 재현했다.

Xcode 27.2에서 Swift 컴파일러는 SwiftUI의 `Int` 보간을 기존 `%lld` 키로 기록했다. 별도의 `extractLocStrings -SwiftUI`는 서식 지정자가 생략된 다섯 키를 `%@`로 기록했다. 카탈로그에 번역이 포함된 `%lld`와 비어 있는 `%@`가 함께 남은 이유다.

## Solution

| 파일 | 변경 |
|---|---|
| `WatchIntakeView.swift` | 컵 수 두 형태, 잔당 카페인, 기록 확인의 음료량 두 형태에 `specifier: "%lld"` 지정 |
| Watch `Localizable.xcstrings` | 비어 있는 `%@` 항목 다섯 개 제거 |
| `test_format_xcstrings.py` | 기존 실제 추출 테스트에서 Watch 키 다섯 개와 중복 키 부재 검사 |

기존 번역과 카탈로그 항목은 JSON으로 비교해 동일함을 확인했다. watchOS SDK로 다섯 표현을 각각 수정 전후에 컴파일한 결과 `.stringsdata`도 동일했다. 카탈로그 단위 테스트 13개, formatter, Watch 앱을 포함한 iOS 빌드 및 빌드 후 카탈로그 검사를 통과했다.

## Prevention

- 카탈로그에 빈 `%@`가 생기면 Swift 컴파일러 추출 결과와 `extractLocStrings` 결과를 모두 확인한다. 정수의 두 결과가 다르고 번역된 `%lld`가 있다면 SwiftUI 정수 보간에 서식 지정자를 명시한다.
- `swift scripts/format-xcstrings.swift --check --check-manual`과 `python3 -B -m unittest scripts.tests.test_format_xcstrings`로 확인한다. 새 라벨은 실제 추출 결과에서 올바른 키를 확인한다.

## Lessons Learned

빈 카탈로그 키만으로 런타임에 번역이 빠졌다고 판단할 수 없다. 이 사례에서는 두 추출기의 결과를 비교해 기존 번역과 표시를 보존하면서 CI를 복구할 수 있었다.
