---
tags: [nacre, motion, avplayer, swiftui, visual-audit]
category: architecture
date: 2026-12-29
severity: important
status: reviewed
related_files: [DUNE/Presentation/Shared/Components/ArtistThemeBackground.swift, DUNE/Presentation/Shared/Components/ArtistThemeEdition.swift, DUNEUITests/Visual/ArtistThemeNativeUITests.swift]
related_solutions: [2026-12-29-nacre-tab-artwork.md]
---

# 자개 원화의 움직임과 실제 재생 확인

## 문제

정지 원화에 반사광만 지나가서 작은 화면에서 움직임을 알아보기 어려웠다. 배경색 차이로 그림 왼쪽 경계도 보였다. 웰니스는 정지 상태였다.

## 해결

[시안](../../design/theme-map/themes/nacre-flight.html)의 캔버스에서 각 장면을 30fps로 108프레임씩 출력했다. 흑칠과 백자색의 네 탭에 각각 같은 이름의 JPG와 H.264 MP4를 짝지었다. 기존 ArtistMotionPlayer가 활성 탭의 무음 영상을 3.6초마다 반복한다. 포스터와 영상의 왼쪽 가장자리에 같은 배경 그라데이션을 적용한다. 상세, 동작 줄이기, 저전력에서는 정지 원화가 보인다.

## 예방

같은 요소라도 밝기별 원화에서 외곽선이 다르다. 밝은 초승달의 끝이 기존 마스크의 141px 경계보다 아래에 있어 146px까지 포함했다. Duo에서는 접근성 트리 재조회가 한 주기와 겹칠 수 있다. 첫 캡처에서 화면 요소를 확인하고 두 번째는 화면을 바로 찍는다. 이미지를 비교할 때는 시간 표시와 점수 영역을 제외한다. 기존 규칙과 이 사례로 충분해 공통 지침은 추가하지 않았다.

## 검증

iOS 빌드와 작가 테마 단위 테스트 8건, iPhone 4건, iPad 2건, Duo 접힘·펼침 각 2건이 통과했다. 밝은 초승달 수정 후 iPhone과 iPad에서 각 1건, 촬영 간격 조정 후 Duo 접힘에서 1건을 다시 통과했다. [실제 화면과 출처](../../design/phone-design-map/actual/nacre-motion-2026-12-29/index.html)의 32쌍에서 원화 영역의 변화를 확인했다. 실기기와 저전력·동작 줄이기 실화면은 별도 확인 대상이다.

## 새 소식 후보

설정에서 모양을 열고 자개를 적용하세요. 활동에서 까치가 두 번 날갯짓하고, 웰니스에서는 초승달 아래 잠든 새가 숨을 쉽니다. [활동 첫 장면](../../design/phone-design-map/actual/nacre-motion-2026-12-29/phone-dark-A01-1.png) · [날갯짓](../../design/phone-design-map/actual/nacre-motion-2026-12-29/phone-dark-A01-2.png)

릴리스 버전이 정해지면 공지 문구와 실제 메뉴 이름을 대조하고 카탈로그에 등록한다.
