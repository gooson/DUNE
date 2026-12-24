---
tags: [swiftui, workout-share, cardio-atlas, mapkit, route-privacy, accessibility, xctest]
category: architecture
date: 2026-12-24
severity: important
related_files:
  - DUNE/Presentation/Exercise/CardioAtlas/CardioEditionPreview.swift
  - DUNE/Presentation/Exercise/CardioAtlas/CardioEditionShareView.swift
  - DUNE/Presentation/Exercise/CardioAtlas/CardioShareMetrics.swift
  - DUNEUITests/Visual/CardioEditionUITests.swift
related_solutions: [2026-12-12-workout-share-editions, 2026-12-21-share-poster-visual-redesign]
---

# 운동 공유에서 편집과 내보내기를 같은 이미지에 연결하기

## Problem

운동 상세의 공유 화면은 항목을 선택한 뒤 미리보기로 이동했다. 값을 다시 바꾸려면 설정으로 돌아가야 했다. 장소 이름과 경로를 함께 제어해 장소만 기록한 운동에서도 공개 범위를 구분하기 어려웠다.

실시간 편집에서는 지도 요청이 늦게 완료되면 방금 숨긴 정보가 이전 이미지에 남을 수 있다. 또한 SwiftUI의 DisclosureGroup에 지정한 식별자가 하위 스위치에도 적용되어 XCTest에서 개별 항목을 찾지 못했다.

## Solution

| 파일 | 처리 |
|---|---|
| CardioAtlasSection | 앱 기록 W27과 건강 앱 기록 W28에서 같은 편집 화면을 연다. |
| CardioShareMetrics | 원본 위치가 바뀔 때만 경로 양 끝 300m씩을 제외한다. 준비된 사본에서 장소 이름과 경로를 각각 숨긴다. |
| CardioEditionPreview | 현재 입력과 완성된 이미지의 요청을 대조한다. 같은 경로·테마·밝기의 지도는 재사용한다. 지도가 없으면 원화와 제외 사유를 표시한다. |
| CardioEditionShareView | 독립된 펼치기 버튼과 각 스위치에 식별자를 부여한다. 날짜, QR과 기록된 항목은 기본 ON이다. |

현재 요청에 대응하는 이미지가 있을 때만 저장과 공유 동작을 표시한다.

```swift
let currentResult = result?.request == request ? result : nil
```

## Prevention

- CardioEditionTests에서 위치 없음, 장소만, 경로만, 둘 다 표시하는 조합의 PNG와 접근성 설명을 비교한다.
- CardioEditionUITests에서 스위치 값과 이미지 설명이 함께 갱신될 때까지 기다린다. 장소만 있는 운동에서는 경로 선택을 숨기고, 누락된 측정값은 미기록으로 표시한다.
- Duo 접힘 화면에서 스크롤 후 내비게이션 바가 접히면 상단으로 돌아가 닫기를 누른다. 펼침에서는 건강 앱 기록의 더 보기에서 공유를 찾는다.

## Lessons Learned

이미지가 존재한다는 사실만으로 편집 완료를 판정하면 직전 이미지가 검사를 통과할 수 있다. 바뀐 위치 상태와 이미지 설명을 읽고 실제 캡처의 지도와 장소 이름까지 대조한다.

단위 테스트 7개와 iPhone 7개 경로가 통과했다. iPhone에서는 초기 통과 3개를 유지하고 식별자 수정 뒤 실패했던 4개만 다시 실행했다. iPad와 Duo 접힘·펼침은 각각 두 경로를 통과했다. 합성 운동 기록을 사용했고 시스템 공유와 파일 선택은 창을 열고 취소했다.

[구현 계획](../../plans/2026-12-24-workout-share-live.md) · [실제 화면 55장 및 접근성 정보](../../design/phone-design-map/actual/workout-share-live-2026-12-24/index.html)
