---
topic: Watch 실내 달리기 경사도 한 화면 배치
date: 2026-12-01
status: implemented
confidence: high
related_solutions:
  - docs/solutions/general/2026-11-06-workout-spacing-zones-and-indoor-place.md
  - docs/solutions/general/2026-03-02-watchos-button-overflow-fix.md
related_brainstorms: []
---

# Watch 실내 달리기 경사도 한 화면 배치

## 목표

Watch 실내 달리기 거리 화면 C14·C15에서 거리 제목 오른쪽에 경사도 버튼을 둔다. 거리 숫자에는 다음 줄 전체 폭을 사용하며 경과 시간·평균 페이스·심박·존을 첫 화면에서 읽을 수 있게 한다. 사용자가 선택한 [A안](../design/layout-map/watch-incline-compact-proposal.md)을 구현한다.

## 접근

기존 경사도 버튼에 Watch 전용 상단 표현을 추가한다. 편집 시트, 접근성 이름과 값, 계산·기록, iPhone·운동 시작·걷기 호출부의 기본 버튼을 재사용한다. 상단 표현은 compact 시각 높이와 44pt 터치 영역을 별도로 잡고, 가독성이 우선되는 큰 접근성 글씨에서는 전체 버튼이 들어오는 스크롤 배치를 사용한다. 계획 기준은 [Apple 버튼 지침](https://developer.apple.com/design/human-interface-guidelines/buttons)과 [SwiftUI hit testing](https://developer.apple.com/documentation/swiftui/view/contentshape(_:eofill:))이다.

하단 가로 버튼은 작은 화면에서 페이지 표시와 세로 공간을 더 많이 공유해 선택하지 않았다. 큰 숫자 옆에 값과 버튼을 수평 배치하는 대안은 긴 거리 수치의 폭을 줄이므로 제목 줄을 활용한다.

## 영향 파일 및 구현

| 파일 | 변경 |
| --- | --- |
| DUNEWatch/Views/Cardio/CardioDistanceMetricsPage.swift | 실내 달리기용 경사도 제목 줄과 세로 간격·접근성 글씨 대응 |
| Shared/TreadmillInclineViews.swift | watchOS에서만 사용하는 상단 버튼 표현 |
| DUNEWatchUITests/Smoke/WatchWorkoutFlowSmokeTests.swift | 스크롤 전 버튼·심박 존 프레임, 편집·적용·기록, 일시 정지 캡처 |
| docs/design/layout-map, docs/design/theme-map, docs/design/phone-design-map | 시안 승인 이력과 C14·C15 네이티브 캡처 연결 |

1. 디자인맵에 A안을 승인으로 표시한다.
2. 거리 제목 줄과 경사도 버튼을 적용한다. 정지 상태는 같은 제목 영역에서 읽고 수정한다.
3. 기존 XCUI 경사도 테스트에 첫 화면의 표시와 상단 배치 검증을 추가한다. 제안 기기인 40mm와 첨부와 같은 46mm 비율을 순차 실행하고 결과를 디자인맵에 등록한다.

## 경계 조건과 검증

- 기본 0%, 0.5% 간격, 적용 후 복귀와 종료 후 이력을 확인한다.
- 작거나 큰 Watch, 기존 번역, 긴 거리·시간, 일시 정지, 심박 미수신, 큰 접근성 글씨를 리뷰한다. 큰 접근성 글씨와 실기기 상태는 실제로 실행한 범위를 별도 기록한다.
- 40mm에서 실내 달리기·실내 걷기·야외 경사도 부재를 대표 UI selector로 확인한다. 46mm에서는 실내 달리기 흐름과 C14·C15 캡처를 확인한다.
- 변경하는 계산 분기가 없다. Watch UI 실행의 빌드 결과를 사용하며, 공용 SwiftUI 버튼의 iOS 기본 호출부도 변경 전 경로를 코드 리뷰로 확인한다.
- 같은 소스의 실제 PNG에서 터치 영역·존 막대·페이지 표시의 간격을 확인한다. 캡처가 없는 경우 미검증 기기·화면을 명시한다.
