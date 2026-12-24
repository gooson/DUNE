---
tags: [cardio-atlas, route-privacy, mapkit, imagerenderer, swiftui, png, duo]
category: architecture
date: 2026-12-12
severity: important
related_files:
  - DUNE/Presentation/Exercise/CardioAtlas/CardioEditionPreview.swift
  - DUNE/Presentation/Exercise/CardioAtlas/CardioShareMetrics.swift
  - DUNE/Presentation/Exercise/CardioAtlas/CardioEditionMap.swift
  - DUNEUITests/Visual/CardioEditionUITests.swift
related_solutions: [2026-10-29-cardio-atlas-real-location-and-achievements, 2026-03-08-share-image-renderer-proposed-size]
---

# 운동 이미지의 위치 공개와 테마 지도

## 2026-12-24 변경

[현재 화면](../../design/phone-design-map/actual/workout-share-live-2026-12-24/index.html)은 W27·W28 공유 진입 시 바로 이미지를 표시한다. 날짜와 QR, 기록된 지표와 장소 이름·경로는 기본 ON이다. 장소 이름과 경로를 독립적으로 제어하며 공개 이미지와 현재 설정이 일치할 때만 내보낸다. 아래는 12월 12일 당시 흐름이다.

## Problem

앱 기록과 건강 앱 기록에서 같은 공유 카드를 만들 때 미리보기 이후 늦게 도착한 위치나 심박이 출력에 섞일 수 있다. 원본 제목에도 지명이 들어갈 수 있다. 지도 타일을 기다리다 실패하면 저장까지 막힐 수 있다.

## Solution

| 파일 | 책임 |
|---|---|
| CardioAtlasSection | 기존 기록 조회 결과와 두 상세의 운동 당시 값 연결 |
| CardioShareMetrics | 유효한 값과 공개 가능한 경로의 사본 생성 |
| CardioEditionShareView | 위치와 심박은 끈 상태로 시작하고 선택값을 미리보기 입력에 고정 |
| CardioEditionMap | 보호된 경로의 구간을 유지해 최대 720점을 그린 뒤 원화와 지도 합성 |
| CardioEditionPreview | 360×600pt를 3배로 렌더링하고 같은 UIImage를 PNG로 저장·공유 |

```swift
source.shareLocation(showPlace: location, trimDistanceMeters: 300)
```

위치를 꺼 두면 지도를 요청하지 않는다. 켜면 시작과 끝 각각 300m를 제외하며, 경로가 짧으면 기록된 장소 이름만 남을 수 있다. 사용자가 쓴 운동 제목 대신 활동 종류를 쓴다. 지도 조회가 실패하면 지도가 빠졌음을 알리고 재시도를 제공한다. 원화와 선택 지표는 저장할 수 있다.

## Prevention

- CardioEditionTests에서 위치를 끈 상태에 지도 이미지를 강제로 전달해도 PNG가 같은지 확인한다. 공개 상태에서는 지도 유무에 따라 PNG가 달라야 한다. 4천 점 구간 경계와 두 형식 × 두 테마도 확인한다.
- CardioEditionUITests에서 W27과 W28을 각각 열고 공개·비공개 전환과 돌아가기를 확인한다. iPhone에서는 시스템 공유와 파일 선택을 열어 취소한다. 실제 전송이나 파일 기록은 수행하지 않는다.
- Duo 내부 패널에서는 W28의 공유가 더 보기로 이동할 수 있다. XCTest의 기본 첨부가 검은 화면이면 DuoAudit의 VisualAudit.capture와 두 패널 동시 캡처를 사용한다. devicectl의 활성 패널, 실제 PNG와 접근성 프레임을 대조한다. 이번 환경은 수치 각도 조회를 지원하지 않았다.

## Lessons Learned

지도를 카드에 맞춰 착색한 후 마지막에 경로를 그려야 가장자리의 그라데이션이 경로까지 흐리게 만들지 않는다. 위치 공개는 설정과 실제 출력 양쪽에서 검증한다. 4천 점 테스트의 전체 실행 시간은 물리 기기의 프레임 지연을 나타내지 않는다.

[승인 시안과 배치](../../design/layout-map/workout-share-editions.md) · [실제 화면 41장](../../design/phone-design-map/actual/workout-share-editions-2026-12-12/index.html)
