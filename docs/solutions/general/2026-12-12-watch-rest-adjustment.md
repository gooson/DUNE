---
tags: [watchos, rest-timer, long-press, swiftui, xctest]
category: general
date: 2026-12-12
severity: minor
related_files:
  - DUNEWatch/Views/RestTimerView.swift
  - DUNEWatchTests/WatchRestCountdownTests.swift
  - DUNEWatchUITests/Smoke/WatchSetRPEEntryUITests.swift
related_solutions:
  - docs/solutions/general/2026-10-14-watch-rest-timer-rpe-layout.md
  - docs/solutions/design/2026-12-01-maritime-single-shot-themes.md
---

# Watch 세트 휴식 시간 10초 조절

## 문제

세트 사이의 휴식 화면에서 30초 연장만 할 수 있었다. 40mm Watch에서는 44pt 조작 영역을 유지하면서 두 번째 행을 넣으면 카운트다운 링이 작아진다.

## 해결

| 변경 파일 | 동작 |
| --- | --- |
| `RestTimerView.swift` | 짧은 탭은 30초를 연장하고 길게 누르면 같은 행에 10초 감소·연장·완료를 표시한다. VoiceOver 사용자화 동작에도 시간 조절을 제공한다. |
| `WatchRestCountdownTests.swift` | 배정 시간과 남은 시간의 공통 변경, 600초 상한, 10초 감소 경계와 만료를 확인한다. |
| `WatchSetRPEEntryUITests.swift` | 두 크기에서 실제 세트 뒤의 제스처, 변화량, 첫 화면 터치 영역과 만료 후 다음 세트 진입을 확인한다. |

`LongPressGesture(minimumDuration: 0.5).exclusively(before: TapGesture())`로 한 번의 터치를 하나의 행동에 연결한다. 카운트다운의 경과는 시작 시각으로 계산하며 변경된 배정 시간에서 뺀다. 조절 행을 열거나 닫아도 경과가 이어지고, 기존 운동 콜백은 만료 시점의 배정 시간을 받는다.

## 예방과 검증

- 길게 누른 직후 시간 변화량과 조절 중 지속되는 카운트다운을 각각 검사한다. 터치 영역은 첫 viewport에서 확인한다.
- 휴식 화면에 집중하는 테스트는 Watch 홈의 최근 운동 fixture에서 실제 운동을 시작한다. 46mm 첫 시도에서 마지막에 놓인 전체 운동 카드를 찾지 못한 화면에는 최근 운동 카드가 이미 표시되고 있었다.
- 기본 화면 캡처에서는 기존 `-workoutBackupIncomplete NO`를 사용하고 가리는 경고가 없는지 검사한다. 버튼을 누를 수 있더라도 백업 배너가 캡처 일부를 가릴 수 있다.
- Watch 단위 테스트 5개, 40mm UI 2개와 46mm UI 1개를 통과했다. 실제 화면과 테스트 출처를 함께 보존했다. [40mm·46mm 실제 화면](../../design/phone-design-map/actual/watch-rest-adjustment-2026-12-12/index.html)

## 배운 점

제스처를 붙인 버튼은 접근성 식별자만으로 확인하기 어렵다. 실제 길게 누르기와 화면 캡처를 함께 검사하면 중복 동작과 시각적으로 가려진 상태를 구분할 수 있다.
