---
tags: [swiftui, sharelink, imagerenderer, png, privacy, accessibility, hero-card, workout-load, timeline]
category: architecture
date: 2026-12-18
severity: important
related_files:
  - DUNE/Presentation/Shared/HeroShare/HeroShareSnapshot.swift
  - DUNE/Presentation/Shared/HeroShare/HeroSharePreview.swift
  - DUNE/Presentation/Shared/HeroShare/HeroSharePoster.swift
  - DUNE/Presentation/Activity/DailyWorkoutLoadView.swift
  - DUNE/Presentation/Exercise/Components/ShareImageSheet.swift
  - DUNE/Presentation/Exercise/CardioAtlas/CardioEditionPreview.swift
  - DUNETests/HeroShareTests.swift
  - DUNEUITests/Visual/HeroShareUITests.swift
related_solutions: [2026-12-15-hero-share-images, 2026-12-12-workout-share-editions, 2026-03-08-share-image-renderer-proposed-size]
---

# 14종의 기록에 공통 이미지 공유 적용

## Problem

개별 카드에 추가된 공유 아이콘이 상세 이동과 같은 줄에 놓이면 탭 영역과 시각적 위계가 충돌한다. 새 지표를 기존 이미지 공유에 연결할 때 타임라인의 기록 시각, 부분 측정 상태, 잘못된 날짜, 수면 신뢰도, 신체 나이의 만 나이 등이 포스터에 의도치 않게 포함될 수 있다. 운동 이미지에서 선택을 바꾼 뒤 이전 PNG를 내보내는 비동기 상태도 발견됐다.

## Solution

| 파일 또는 기능 | 변경 |
| --- | --- |
| HeroShareSnapshot | 기존 5종에 인사이트·타임라인·회복과 수면·운동량·오늘 밤 수면·신체 나이를 추가했다. 각 화면에서 보여 주는 값과 공개할 요약을 이미지 생성 시점에 고정한다. |
| HeroShareFooter / ShareCardIcon | 상세 이동과 독립된 하단 아이콘, 선, 44pt 터치 영역을 재사용한다. 공유 시트의 VoiceOver 레이블은 지표를 설명한다. |
| HeroSharePoster / HeroSharePreview | 두 고정 비율, 앱 테마, 라이트/다크, 날짜 및 선택적 시각을 반영한다. 렌더 요청 전체가 최신 결과와 일치할 때 공유를 활성화한다. |
| WorkoutLoadDisplay | 카드와 PNG, VoiceOver가 동일한 소수점 형식으로 운동 점수와 범위를 표시한다. |
| ShareImageSheet / CardioEditionPreview | 전문 운동·개인 기록·아틀라스 렌더링을 유지하면서 공통 선택 항목과 진입 아이콘을 적용한다. 날짜나 경로 선택 변경 시 현재 PNG만 내보낸다. |

```swift
if let result, result.request == request, let image = result.image {
    actions(image)
}
```

타임라인 요약은 일반 기록 분류와 선택된 시각만 유지한다. 일반 포스터는 날짜 숨김으로 시작한다. 위치와 심박을 포함하는 운동 이미지는 기존의 명시적 선택을 유지한다. 신체 나이는 Beta·추정·부분 기록을 표시하며 생년월일과 만 나이를 내보내지 않는다.

## Prevention

- 새 지표를 연결할 때 실제 값, 관찰된 0, 부분 기록, 데이터 없음의 의미를 화면과 포스터에서 같이 확인한다.
- 공유 버튼을 상세 NavigationLink 밖에서 독립적으로 제공하고, 카드의 장식 foreground가 미리보기까지 전파될 경우 의미 기반 색과 테마의 prominentButtonForegroundColor를 지정한다.
- 렌더 요청 전체를 결과와 비교하고 날짜·비율·테마·시각·경로 선택이 바뀌면 이전 내보내기 동작을 잠근다.
- 긴 타임라인은 표시한 개수와 전체 개수를 기록한다. 접근성 값도 동일한 요약과 선택된 시각을 설명한다.
- 합성 데이터 실제 캡처를 기기, 상태, 테스트, 소스 커밋과 함께 등록한다. 이전 PNG를 새로운 UI의 검증 근거로 사용하지 않는다.

## Lessons Learned

카드 배경의 장식적인 밝은 글자색을 그대로 상속받은 습관 공유 시트의 옵션 문구가 밝은 배경에서 읽기 어려웠다. 실제 캡처를 통해 레이아웃과 렌더 결괏값뿐 아니라 색상 대비와 숫자 형식까지 확인하고 시트의 의미 기반 foreground와 버튼 대비 색을 적용했다. 빈 대시보드가 에너지 카드를 숨기는 생산 동작은 유지하며 명시적 UI 테스트 시드에서만 값을 노출했다.

## 새로운 기능 공지 후보

- ID `unified-share-cards`, 공개 버전 미배정.
- 제목 **오늘의 기록을 한 장으로**. 오늘·활동·웰니스·라이프와 운동 기록의 카드 아래 공유 아이콘을 눌러 이미지 미리보기를 열고 피드나 스토리 비율을 선택할 수 있다. 날짜와 타임라인 시각은 필요한 경우 켠다.
- 시작 경로 Today 오늘의 인사이트 → 카드 하단 공유 아이콘 → 이미지 비율·테마 선택 → 이미지 공유. 기록이 없으면 해당 공유 아이콘은 표시되지 않는다.
- 화면 1 [오늘의 인사이트 진입](../../design/phone-design-map/actual/unified-share-2026-12-18/iphone/today-insight-root.png). 캡션 카드 아래의 아이콘을 누르세요. 대체 텍스트 오늘의 인사이트 카드와 독립 공유 아이콘.
- 화면 2 [하루 타임라인 미리보기](../../design/phone-design-map/actual/unified-share-2026-12-18/iphone/timeline-preview.png). 캡션 피드와 스토리 비율, 테마, 밝기와 공개 항목을 선택하세요. 대체 텍스트 타임라인 이미지와 날짜 및 기록 시각 토글.
- 화면 3 [시스템 공유창](../../design/phone-design-map/actual/unified-share-2026-12-18/iphone/system-sheet.png). 캡션 이미지 공유를 눌러 저장하거나 원하는 앱으로 보낼 수 있어요. 대체 텍스트 iPhone 시스템 공유 창.
- 합성 기록, 실제 화면 전체 캡처. 기기·언어·소스·상태는 [검증 갤러리의 manifest](../../design/phone-design-map/actual/unified-share-2026-12-18/manifest.json)를 참조한다. 대상 버전이 확정되면 공지 카탈로그에 배정한다.
