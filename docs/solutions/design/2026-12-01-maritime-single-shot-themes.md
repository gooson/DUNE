---
tags: [swiftui, avfoundation, accessibility, themes, watchos, xcuitest]
category: design
date: 2026-12-01
severity: important
related_files:
  - DUNE/Presentation/Shared/Components/ArtistThemeBackground.swift
  - DUNE/Presentation/Shared/Components/WaveShape.swift
  - DUNETests/ArtistThemeEditionTests.swift
  - DUNEWatchUITests/Smoke/WatchThemeMatrixUITests.swift
related_solutions:
  - ../architecture/2026-11-19-artist-theme-native-rollout.md
  - ../architecture/2026-11-20-artist-theme-audio-isolation.md
---

# 앱 복귀 후에도 한 번만 재생하는 테마

## 문제

붉은 항적의 뱃머리와 정적을 가르는 손의 잔 위에서는 파형이 한 번 지나가야 한다. 기존 배경은 앱이 일시 정지되면 SwiftUI 뷰의 identity를 바꿔 반복 애니메이션을 취소했다. 이 방식은 단발 배경이 보관하는 재생 상태까지 지워, 복귀한 화면에서 영상을 다시 만들 수 있었다.

같은 원화도 실제 내비게이션 제목과 겹치면 가독성이 달라졌다. Watch에 남은 백업 경고는 탐색을 막지 않아 UI 검사가 통과했지만 캡처의 위쪽 절반을 가렸다.

## 해결

두 테마에는 마지막 프레임에서 정지하는 무음 AVPlayer를 사용한다. 같은 테마의 화면을 일시 정지할 때 배경 identity를 보존해 재생 중단 상태가 유지된다. 테마 선택 자체가 바뀌면 기존 테마 식별자로 배경을 교체한다. 동작 줄이기와 저전력에서는 번들 포스터를 쓴다. Watch 원화는 기기 크기에 맞춘 정지 이미지다.

라이트 탭과 상세 화면에서는 제목이 걸치는 왼쪽 영역만 원화 위에 밝게 처리했다. iPhone 18 Pro의 동일한 T03·T04 제목 영역에서 검은 글자 획을 제외한 인근 픽셀의 하위 5% 휘도로 검정 대비를 추정했다. 붉은 항적은 오늘 2.83→7.11, 상세 2.78→5.48이었다. 정적을 가르는 손은 오늘 2.26→6.94, 상세 2.17→5.25였다. 이 측정은 해당 네 캡처에서 보정 전후를 비교한다.

## 재현과 검증

- `DUNETests/ArtistThemeEditionTests`는 디코딩된 영상이 화면에서 재생되고 오디오 세션에서 분리되며 끝 시각에 멈추는지 확인한다. 별도의 호스팅 윈도에서 비활성화나 동작 억제 뒤 실제 플레이어 뷰가 다시 생기는지도 검사한다.
- iPhone에서는 두 테마를 설정에서 직접 선택하고 앱을 종료한 뒤 다시 열어 선택 표시를 확인한다. 갤러리·오늘·컨디션 상세와 네 탭에서 뱃머리 또는 손의 위치를 확인한다.
- Watch의 정상 상태 테마 캡처에서는 기존 `-workoutBackupIncomplete NO` 테스트 인자를 사용하고, 매 캡처 직전에 백업 경고가 화면에 없는지 확인한다. 실제 백업 경고를 표시하는 앱 동작은 별도 시나리오에서 검사할 수 있다.

[두 테마의 기기별 실제 화면](../../design/phone-design-map/actual/maritime-theme-2026-12-01/index.html) · [설정 및 화면별 배치 기준](../../design/layout-map/maritime-theme-editions.md)
