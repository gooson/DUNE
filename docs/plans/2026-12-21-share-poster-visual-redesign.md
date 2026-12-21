---
topic: Share poster visual redesign
tags: [share, swiftui, poster, privacy, testing]
category: plan
date: 2026-12-21
status: implemented
confidence: high
related_solutions: [2026-12-18-unified-share-cards, 2026-12-15-hero-share-images, 2026-12-12-workout-share-editions]
related_brainstorms: [2026-12-15-social-share-cards]
---

# 공유 이미지 15종 재설계 계획

## Context

승인된 [Astra 시안](../design/layout-map/share-redesign-preview.html)에 따라 실제 화면의 핵심 지표와 대표 그래픽을 공유 이미지에 담는다. 오늘 인사이트의 걸음 수와 운동별 기록, 타임라인의 운동명과 시간·길이 등 기존 공유에서 빠졌던 요약을 복원한다. 저장소에 등록한 시안은 합성 데이터만 사용한다.

## Requirements and approach

- 히어로 공유 11종, 운동 기록, 개인 기록, 배지 컬렉션, 유산소 아틀라스·에디션의 진입 경로를 유지한다. 기존 `ImageRenderer`, 원화, 테마, localization, PNG 인코딩을 재사용한다.
- 에너지 배터리와 추세, 컨디션 링과 추세, 인사이트 운동 시간 비중과 걸음 수, 타임라인 24시간 시계와 행, 수면 부족 링과 막대, 준비도·웰니스 점수 링과 근거, 운동량 게이지, 오늘 밤 수면 엠블럼과 예측 점수, 신체 나이 기록 범위, 습관 달성 링, 세트별 운동 정보, 개인 기록 비교, 배지 원화와 유산소 선택 경로를 표현한다.
- 날짜, 기록 시각, 운동명, 출처와 QR은 필요할 때 켠다. 습관·계획의 개인 제목과 원본 건강 기록은 제외하고 현재 선택과 일치하는 이미지에서만 공유를 활성화한다. 미수신·부분 기록·보정 상태, 추정값과 과거 기록을 그대로 표현한다.
- 피드·스토리, 테마, 밝기, 공개 옵션과 미리보기 및 시스템 공유를 일관된 흐름으로 제공하며 오류 시 재시도를 유지한다.
- 화면 캡처를 직접 공유하면 앱의 무관한 정보와 비율이 함께 들어가며, 새 export 엔진은 기존 렌더러와 중복되므로 고정 스냅샷과 네이티브 포스터 확장 방식을 선택한다.

## Affected Files

| 범위 | 파일 |
|---|---|
| 히어로 공유 | `DUNE/Presentation/Shared/HeroShare/{HeroShareSnapshot,HeroSharePoster,HeroSharePreview}.swift` |
| 자료 생산자 | `TodayHeroShareSnapshot.swift`, `TodayTimelineView.swift`, `WellnessRecordCoverageView.swift` |
| 운동·개인 기록·배지·유산소 | `ShareImageSheet.swift`, `SpecializedSharePoster.swift`, `WorkoutShareCard.swift`, `WorkoutShareService.swift`, `PRShareCard.swift`, `PRShareService.swift`, `BadgeCollectionShare.swift`, `CardioAtlasShareView.swift`, `CardioEditionPreview.swift` |
| 번역 | `Shared/Resources/Localizable.xcstrings`의 수동 항목과 기존 번역 |
| 테스트 | `DUNETests`의 `HeroShareTests`, `TodayHeroShareSnapshotTests`, `ActivityWellnessShareSnapshotTests`, `WorkoutShareServiceTests`, `PRShareServiceTests`, `BadgeCollectionShareTests`, `CardioAtlasShareRenderingTests`, `CardioEditionTests`, `DUNEUITests/Visual`의 `HeroShareUITests`, `UnifiedBadgeCollectionUITests`, `CardioEditionUITests` |
| 문서 | 승인 레이아웃 맵, 실제 캡처와 검증 출처, 기능 공지 후보 |

## Implementation Steps

1. 실제 자료에서 표시용 요약을 고정하고 이름·출처·시각을 개별 공개 옵션으로 연결한다. 원본 기록을 포함하지 않으며 누락과 관측된 0을 검증한다.
2. 11종 히어로 포스터와 공유 미리보기를 재구성한다. 360pt 고정 렌더 캔버스와 3배 출력, 테마 원화, 대표 그래픽, QR 선택을 적용한다.
3. 운동·개인 기록·배지 및 유산소 포스터와 미리보기를 수정한다. 위치·심박 등 기존 공개 제어와 내보내기 비율을 유지한다.
4. 실제 앱 진입점에서 15종 렌더링 및 주요 공개·비율·테마 옵션을 독립 selector로 확인한다. 영향받는 전용 iPhone, iPad, Duo 접힘·펼침을 검증하고 새 캡처와 출처를 등록한다.
5. 보안, 성능, 구조, 자료 무결성, 단순성, UI/UX 품질을 검토한다. 발견사항을 수정하고 해결 기록과 실제 UI 게이트를 충족한 경우에만 일반 머지한다.

## Edge cases and testing

- 유효한 0, 누락·부분 기록, 계산 중, 기록 사이의 공백과 과거 선택일을 사실대로 표현한다. 알 수 없는 기록 시각은 추정하지 않고 길이가 긴 목록은 전체 건수와 표시 범위를 알린다. 위치와 이름, 날짜와 시각은 독립 공개 제어를 유지한다.
- 관련 단위 테스트 8개 suite에서 고정 자료, 1080×1350/1920 PNG, QR 공개와 경로 비공개를 확인한다. UI는 15종의 실제 공유 버튼과 관련 옵션만 표준 실행기로 실행한다. 새로운 기능 이외의 전체 회귀는 범위에 포함하지 않는다. 빌드와 단위·UI 검증은 작업당 한 실행, 전용 시뮬레이터와 2개 build job 기준을 적용한다.
- 긴 번역, 안전 영역, 옵션 변경 후 이전 PNG 내보내기, 렌더 메모리, 건강 자료 누락 및 검증 환경 실패가 위험 요소다. 고정 출력 크기, 결과 요청 일치, 유효값 제한, 명시적 재시도와 실제 기기별 캡처로 확인한다. 요청된 UI 검증이 미실행 또는 실패한 상태에서는 머지하지 않는다.

## Verification

[실제 앱 공유 갤러리 31장](../design/phone-design-map/actual/share-redesign-2026-12-21/index.html)과 [해결 기록](../solutions/architecture/2026-12-21-share-poster-visual-redesign.md)을 등록했다. iPhone 15종, iPad와 Duo 대표 공유 경로 및 보완된 공개 옵션을 확인했다. 최초 iPhone UI 26개, 보완 7개, 최신 main 병합 후 영향 경로 8개가 통과했다. 시뮬레이터의 합성 기록을 배포 검증에 사용했다.
최신 소스에서 관련 단위 테스트 8개 스위트 75개와 iPad QR 1개가 추가로 통과했다.
