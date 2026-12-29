---
date: 2026-12-29
status: completed
tags: [nacre, artwork, motion, ios]
---

# 자개 네 탭의 3.6초 애니메이션

## 범위

[까치의 하루](../design/theme-map/themes/nacre-flight.html)의 움직임을 흑칠과 백자색 모두에 적용한다. 기존 4탭 레이아웃의 상단 조작 영역과 오른쪽 여백을 유지한다. 오늘은 꼬리깃, 활동은 두 번의 날갯짓과 활공, 웰니스는 초승달과 호흡, 생활은 잎과 반딧불을 표현한다.

## 영향 파일과 구현

1. DUNE/Resources/ArtistEditions의 원화 8장을 사용해 시안의 768×512 캔버스를 30fps 무음 반복 영상으로 출력한다. 원화의 밝기별 배경색을 사용한다.
2. ArtistThemeEdition의 기존 탭별 mp4 조회와 ArtistThemeBackground의 재생 조건을 재사용한다. NacreReflection을 제거하고 포스터와 영상에 같은 경계 처리를 적용한다.
3. ArtistThemeEditionTests와 ArtistThemeNativeUITests에서 자산과 실제 화면을 확인한다. 테마 맵, 실제 화면 맵, 검증 기록을 갱신한다.

## 위험과 테스트 전략

[자개 배치 기록](../solutions/architecture/2026-12-29-nacre-tab-artwork.md)의 짧은 세로 화면, Duo 세로 탭, 밝기 전환을 확인한다. 화면 이탈, 상세, 동작 줄이기, 저전력에서는 포스터를 유지한다. 영상 준비 중 깜빡임과 배경 경계, 날개와 꼬리의 잘림을 확인한다.

빌드 후 ArtistThemeEditionTests에서 8개 자산의 크기, 무음, 주기와 프레임 차이를 확인한다. 전용 iPhone, iPad, Duo 접힘과 펼침에서 ArtistThemeNativeUITests의 자개 밝은·어두운 루트만 실행한다. 네 탭의 접근성 요소와 연속 캡처를 대조한다. 실제 PNG의 출처를 기록하고 테마 맵 동기화와 diff를 검사한다.
