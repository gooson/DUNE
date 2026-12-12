---
topic: Red Breath theme
tags: [design, theme, swiftui, watchos, widgetkit, avfoundation]
date: 2026-12-12
status: approved
confidence: medium
related_solutions:
  - ../solutions/architecture/2026-11-19-artist-theme-native-rollout.md
  - ../solutions/architecture/2026-11-20-artist-theme-audio-isolation.md
  - ../solutions/design/2026-12-01-maritime-single-shot-themes.md
related_brainstorms: []
---

# 붉은 호흡 테마

## 요구사항

- 설정에서 테마를 선택하고 재실행 후에도 선택이 유지된다.
- Today는 결승선, Activity는 바벨, Wellness는 밴드, Life는 계단 원화를 쓴다. 각 탭의 주홍색 모션은 장면이 보이고 앱이 활성 상태인 동안 계속 반복한다.
- 라이트·다크의 제목과 건강 지표는 기존 정보 위계와 상태색을 유지한다. 동작 줄이기, 저전력, 상세·시트·설정, 위젯과 Watch에는 정지 원화를 쓴다.
- 위젯 3종과 Watch 홈·운동 목록·운동 화면에 공유 테마를 적용한다. Watch 실행 컴플리케이션은 시스템 단색을 사용한다.

## 접근

아홉 작가 테마 및 두 항해 테마의 리소스, 가시성 게이트, 오디오 세션 분리와 설정 계약을 재사용한다. [AVPlayerLooper](https://developer.apple.com/documentation/avfoundation/avplayerlooper)는 대기열에서 무음 클립을 반복한다. [동작 줄이기](https://developer.apple.com/documentation/swiftui/environmentvalues/accessibilityreducemotion)는 기존 SwiftUI 환경 경로에서 처리한다.

| 대안 | 판단 |
|---|---|
| 공용 무음 플레이어와 탭·밝기별 클립 | 기존 수명주기와 오디오 격리를 재사용하며 앱 실행 중 픽셀 연산을 추가하지 않는다. |
| 런타임에서 원화의 색을 분리하고 프레임을 다시 그리기 | 원화를 쉽게 교체할 수 있으나 공유 플레이어와 별개로 화면·전원·접근성 수명주기를 관리해야 한다. |

## 영향 파일

| 경로 | 변경 |
|---|---|
| DUNE Domain·Presentation, AppOwnedBackup, Shared string catalog | 저장 가능한 테마, 팔레트와 표면, 미리보기·복구 |
| ArtistThemeEdition, ArtistThemeBackground, WaveShape, 네 탭 루트 | 탭·밝기별 정지 이미지/영상 선택, 제목 가독성, 재생 범위 |
| DUNE Resources의 ArtistEditions·공유 색 | 네 원화의 밝음·어두움, 무음 루프와 정지 이미지 |
| DUNEWidget, DUNEWatch, DUNEVision의 공유 테마 분기 | 위젯·Watch 정지 이미지와 색, 공유 enum 소비자의 exhaustive 분기 |
| DUNETests, DUNEUITests, DUNEWatchUITests | 테마 저장·리소스·반복 재생, 선택과 화면 캡처 |
| 테마·레이아웃·실제 화면 디자인맵 | 시안 자산·앱 적용·기기별 새 증거 |

## 구현 단계

1. 원화를 자산으로 보존하고 네 장면의 무음 왕복 영상을 라이트·다크로 만든다. 아트워크 크롭과 색은 모션·정지 사이에서 일치시킨다.
2. 테마 값, 공유 팔레트, 번역을 추가하고 설정·위젯·Watch 연결을 재사용한다. 기존 테마의 저장값·선택과 아이콘 행동을 유지한다.
3. 네 루트가 화면 ID를 공용 배경에 넘기고 렌더러는 선택 장면만 표시한다. 동일 테마 상세·시트의 정지 포스터와 기존 테마 동작을 검증한다.
4. 아래 핵심 검사와 캡처를 수행하고 테마 맵을 동기화한다. 실제 증거가 준비된 범위와 미캡처를 구분한다.

## 테스트 전략

- `DUNETests/AppThemeTests`, `ArtistThemeEditionTests`, 관련 복구·검색 검사에서 테마 값, 여덟 자산 쌍, 오디오 없음, 루프와 동작 억제를 확인한다.
- `ArtistThemeNativeUITests`의 새 테마 선택·재실행, 라이트·다크 네 탭과 대표 상세 캡처를 전용 iPhone에서 실행한다. 배치 영향을 받는 iPad 및 Duo에 같은 루트 셀렉터와 자세 readback을 사용한다.
- `WatchThemeMatrixUITests`에서 홈·전체 운동·운동 중을 직접 캡처한다. iOS 위젯 갤러리·위젯에서 현재 테마의 포스터와 데이터 대비를 확인하고 선택 및 딥링크 회귀를 검사한다.
- 빌드·유닛·UI·캡처는 표준 실행기와 전용 기기를 사용해 한 번에 하나씩 실행한다. 빌드는 900초, 관련 테스트는 1200초부터 제한하고 컴파일이 검증된 대상의 별도 재빌드는 피한다.

## 엣지 케이스와 위험

| 조건 | 대응 |
|---|---|
| 화면 전환·일시 정지·저전력 | 공용 재생 게이트와 오디오 연결 해제로 비가시 재생을 방지한다. |
| 다른 탭의 이미지 누락 | 포스터 대체, 리소스 검사에서 누락을 실패로 판정한다. |
| 작은 화면·어두운 제목 뒤 고대비 | 배경 초점과 제목 뒤 음영을 적용하고 실제 캡처에서 확인한다. |
| 관련 에셋이 WidgetKit·Watch 번들에 없음 | 기존 색과 이미지 사용 패턴으로 추가하고 각 타깃의 실제 렌더링을 검증한다. |
| 기존 아이콘 자동색·저장 데이터 | 현재 설치된 스타일의 기본 아이콘 경로와 테마 복구 계약을 유지한다. |
| 환경상 미캡처 | 증거 없이 통과 처리하지 않고 기기·화면 ID와 차단 원인을 남긴다. |
