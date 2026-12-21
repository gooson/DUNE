---
tags: [swiftui, share-poster, image-renderer, health-summary, privacy, accessibility, ui-testing]
category: architecture
date: 2026-12-21
severity: important
related_files: [DUNE/Presentation/Shared/HeroShare/HeroShareSnapshot.swift, DUNE/Presentation/Shared/HeroShare/HeroSharePoster.swift, DUNE/Presentation/Exercise/Components/ShareImageSheet.swift, DUNEUITests/Visual/HeroShareUITests.swift, DUNEUITests/Visual/UnifiedBadgeCollectionUITests.swift]
related_solutions: [2026-12-18-unified-share-cards, 2026-12-15-hero-share-images, 2026-12-12-workout-share-editions]
---

# 공유 이미지에서 핵심 지표와 대표 그래픽 표현

## Problem

오늘 인사이트 공유에는 대표 활동 시간과 운동 건수만, 하루 타임라인 공유에는 기록 수와 반복 아이콘만 나타났다. 화면에서 이미 확인한 걸음 수, 운동별 시간, 타임라인 시각과 종류의 관계를 포스터에서 파악하기 어려웠다. 포스터 입력에 실제 카드의 요약 자료가 전달되지 않고 공통 레이아웃에 지표 하나를 놓는 방식이 원인이었다. QR과 개인 정보의 공개 여부도 서비스별로 달랐다.

## Solution

[Astra 승인 레이아웃](../../design/layout-map/share-redesign-preview.html)을 토대로 고정된 공유 스냅샷과 기존 네이티브 포스터 렌더러를 확장했다.

| 파일 | 변경 |
|---|---|
| `TodayHeroShareSnapshot.swift`, `HeroShareSnapshot.swift` | 실제 걸음·운동·타임라인 자료, 유효한 값·누락·소스와 개별 공개 옵션을 전달한다. |
| `HeroSharePoster.swift`, `HeroSharePreview.swift` | 배터리·종류별 링·시계·시간 비중·근거 그래픽을 그린다. 선택에 맞는 렌더 결과만 공유할 수 있다. |
| `ShareImageSheet.swift`, 운동·PR·배지 포스터 | 다중 비율, 테마·모드·QR 옵션, 전체 폭의 운동 및 비교·배지 이미지를 제공한다. 상단 닫기 버튼을 스크롤 중에도 고정한다. |
| `CardioAtlasShareView.swift`, `CardioEditionPreview.swift` | 기록 정보와 대표 경로 또는 원화를 표시한다. 표시 모드의 잉크와 기존 경로·건강 지표 공개 옵션을 유지한다. |

타임라인의 날짜, 기록 시각, 운동명, 출처를 필요할 때 선택할 수 있다. 습관·계획 제목과 원본 건강 기록은 공유 스냅샷에서 보호한다. 운동별 시간은 실제 양에 따른 비중을 사용하며 알 수 없는 시각·자료를 만들어내지 않는다. 실제 PR 비교 기록이 있으면 이전 값과 개선량을 표시한다.

## Prevention

- 고정된 렌더 캔버스의 포스터와 실제 앱 내 미리보기에서 값·대표 그래픽·번역 길이를 확인한다. 데이터가 없는 경우의 포스터와 실제 0의 표시를 검증한다.
- 공개 옵션의 기본 상태와 각 옵션 변경 후 실제 표시·이미지 상태를 검증한다. 현재 렌더 요청과 완료된 결과가 일치할 때만 내보낸다.
- 큰 화면에서도 팝오버 높이가 낮을 수 있다. 스크롤에 관계없이 닫기 동작을 고정하고, XCTest는 privacy 스위치 전체 프레임을 노출한 후 탭하여 변경된 AX 값을 검사한다.
- 신규 공통 규칙은 필요하지 않다. 이 패턴은 기존 SwiftUI, 개인정보, UI 검증 규칙으로 확인 가능하다.

## Lessons Learned

입력 모델에 원본 카드가 가진 의미 있는 사실을 포함시키면 포스터 레이아웃을 지표에 맞춰 구성할 수 있다. 실제 출력 캡처에서는 단위 테스트로는 찾기 어려운 어색한 여백, 텍스트 밀도, 가려진 컨트롤을 발견했다. iPhone의 15종 공유 경로와 iPad 및 Duo의 대표 상태를 검증할 때 캡처의 실제 장치·selector·소스 커밋을 기록해야 한다.

[실제 화면과 캡처 출처](../../design/phone-design-map/actual/share-redesign-2026-12-21/index.html), [구현 계획](../../plans/2026-12-21-share-poster-visual-redesign.md)

## 기능 공지 후보

기존 공유 화면을 개선한 사용자 공지 대상이다. 공유할 건강·운동 카드에서 공유 버튼을 눌러 피드 또는 스토리 비율과 테마를 선택하고, 포함할 정보를 선택하면 새 이미지를 만들 수 있다. 에너지 배터리, 하루 타임라인, 오늘 인사이트 등 15종의 실제 화면은 위 갤러리에 보존한다.

검증 결과는 iPhone 최초 26개·보완 7개·최종 8개, iPad 최초 3개·최종 1개, Duo 접힘·펼침 각각 에너지와 배지 QR 경로, 단위 테스트 75개다. 6개보다 많은 인사이트 운동 기록의 시간 비중 막대는 표시된 운동 행 범위만 표현하고 실제 전체 건수·시간을 별도로 보존한다.
