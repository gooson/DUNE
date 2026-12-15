---
tags: [swiftui, imagerenderer, sharelink, png, privacy, hero-card, artist-edition]
category: architecture
date: 2026-12-15
severity: important
related_files:
  - DUNE/Presentation/Shared/HeroShare/HeroShareSnapshot.swift
  - DUNE/Presentation/Shared/HeroShare/HeroSharePoster.swift
  - DUNE/Presentation/Shared/HeroShare/HeroSharePreview.swift
  - DUNETests/HeroShareTests.swift
  - DUNEUITests/Visual/HeroShareUITests.swift
related_solutions: [2026-12-12-workout-share-editions, 2026-03-08-share-image-renderer-proposed-size]
---

# 기록을 고정하는 히어로 공유 이미지

## Problem

네 탭의 카드는 건강 근거, 운동 기록, 습관을 함께 보여 준다. 화면을 그대로 공유하면 기록을 보려는 사람에게 필요 없는 값과 날짜까지 이미지에 들어갈 수 있다. 선택한 비율이나 테마가 바뀌는 동안 이전 내보내기가 계속 활성화되면 미리보기와 다른 PNG를 공유할 수도 있다.

## Solution

| 파일 | 책임 |
| --- | --- |
| HeroShareSnapshot | 지표, 확정 시점의 수치, 선택적 날짜와 공개할 요약 근거를 값으로 고정한다. 점수 0과 대상이 있는 습관의 완료 0건은 유효하다. |
| HeroSharePoster | 기본 테마의 정지 원화와 고정 크기 포스터를 그린다. 수치·추세가 우선이며 QR은 배경과 모듈 여백을 보존한다. |
| HeroSharePreview | 현재 테마와 밝기로 시작하고 날짜를 기본 숨김으로 둔다. 비율·테마·밝기·날짜가 현재 렌더 요청과 일치하는 경우에만 시스템 공유를 제공한다. |
| 기존 탭 카드 | 시스템 상세 이동과 공유 버튼을 별도 터치 영역으로 둔다. 현재 화면에 표시되는 기록을 사용한다. |

```swift
renderer.proposedSize = ProposedViewSize(format.size)
renderer.scale = 3
```

미리보기와 `EditionPNG`가 같은 렌더 결과를 사용한다. 원본 HealthKit 객체, 수면·심박 원본, 운동·습관 이름은 스냅샷에 담지 않는다. 추정치는 추정으로, 보정 중인 준비도는 보정 중으로 보여 준다. 에너지 추세의 끊긴 구간은 선으로 잇지 않는다. 날짜를 켰을 때에는 조회 중인 과거 날짜의 스냅샷 날짜가 출력된다.

## Prevention

- 명시적 출력 크기 1080×1350과 1080×1920을 실제 렌더에서 확인하고 QR을 디코딩한다. 날짜와 테마를 바꾸었을 때 내보낸 PNG가 달라지는지도 확인한다.
- XCTest는 새 옵션을 담은 접근성 값이 나타날 때까지 기다린다. 계산용 합성 기록은 앱의 기존 추정 경로를 지나므로 카드와 미리보기의 63%를 대조할 수 있다.
- 정지 원화의 하단을 배경에 합성해 경계가 드러나지 않도록 한다. 이는 앱 캡처의 밝은 피드와 어두운 스토리에서 확인했다.

## Lessons Learned

App Store 경로를 고정하고 지표와 원화를 크게 두면 공유 목적을 살리면서 설치 안내를 작은 QR로 배치할 수 있다. 시트의 실제 배치와 공유 버튼 터치는 시뮬레이터에서 확인한다.

## 새 소식 후보

**오늘의 점수를 이미지로 공유해요**

오늘·활동·웰니스·라이프에서 점수 카드의 공유 아이콘을 눌러 보세요. 피드나 스토리 비율을 고르고, 테마와 밝기를 바꿀 수 있어요. 날짜를 넣으려면 미리보기에서 날짜 표시를 켜세요. 공유할 값이 생기면 카드에 공유 아이콘이 나타나요.

| 화면 | 캡션 |
| --- | --- |
| [오늘 에너지 잔량 카드](../../design/phone-design-map/actual/hero-share-2026-12-15/iphone/today-calculated-root.png) | 에너지 잔량 오른쪽의 공유 아이콘을 누르세요. |
| [피드 미리보기](../../design/phone-design-map/actual/hero-share-2026-12-15/iphone/energy-calculated-preview.png) | 미리보기에서 기록과 날짜 표시를 확인하세요. |
| [스토리 미리보기](../../design/phone-design-map/actual/hero-share-2026-12-15/iphone/energy-story-ocean-dark-date.png) | 스토리 비율과 원하는 테마를 고르세요. |

공지 대상은 iPhone과 iPad이며, 공개 버전 배정 전 후보로 둔다. 화면은 자르지 않은 합성 기록 앱 캡처다. [실제 화면과 출처](../../design/phone-design-map/actual/hero-share-2026-12-15/index.html) · [화면 배치 시안](../../design/layout-map/social-share-cards.html)
