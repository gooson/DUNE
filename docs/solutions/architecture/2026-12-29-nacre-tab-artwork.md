---
tags: [artist-theme, swiftui, nacre, duo, widgetkit, watchos]
category: architecture
date: 2026-12-29
severity: important
status: reviewed
related_files: [DUNE/Presentation/Shared/Components/ArtistThemeEdition.swift, DUNE/Presentation/Shared/Components/ArtistThemeBackground.swift, DUNEUITests/Helpers/UITestHelpers.swift]
---

# 자개 테마의 탭별 원화와 화면 배치

## 문제

기존 작가 테마는 영상이 없으면 로딩에 실패했다. 자개는 원화 8장과 빛 반사만 필요하다. 기존 배치에서 원화가 상단 버튼과 겹쳤고, Duo는 세로 탭이 그림을 가렸다. 비활성 화면을 캡처할 때 XCTest가 중단됐다.

## 해결

ArtistThemeEdition에서 자개만 영상 없이 등록한다. 원화는 밝기와 탭으로 선택하며 NacreReflection은 활성 탭의 정지 이미지 위에 마스크를 이동시킨다. 웰니스, 동작 줄이기, 저전력, 상세 화면에서는 정지한다. NacreRing은 금선 사이의 자개 조각과 진행 끝점을 그린다. 공통 여백은 AppTheme.tabArtworkTopPadding에서 관리한다. 짧은 화면은 오른쪽 조작 영역을 비운다. 테스트는 별도 화면 지정이 없으면 XCUIScreen.main을 사용한다.

## 예방과 교훈

포스터 8장의 개별 크기와 URL, 테마별 글자 대비를 검증한다. 버튼과 원화의 겹침은 선택 상태 검사만으로 확인하기 어렵다. 활성 화면의 PNG를 대조하고 위젯은 시스템 갤러리의 현지화된 앱 이름으로 찾는다. XcodeGen이 SDKROOT를 제거하는 환경에서는 기존 프로젝트를 확인하고 표준 실행기에 --no-regen을 전달한다.

## 검증

iOS 빌드, 단위 테스트 70건, iPhone 4건, iPad 2건, Duo 접힘·펼침 각 2건, Watch 2건, 위젯 갤러리 1건이 통과했다. 변경된 경로만 다시 실행했다. [실제 화면과 출처](../../design/phone-design-map/actual/nacre-2026-12-29/index.html)에서 71장을 확인할 수 있다. 시뮬레이터의 정지 화면을 검토했으며 움직임의 연속 재생과 실기기는 별도 확인 대상이다.

## 새 기능 공지 초안

공지 대상이다. 설정에서 모양을 열고 자개를 선택한 뒤 테마를 적용하세요. 오늘은 보름달을 등진 까치, 활동은 날개를 펼친 까치, 웰니스는 잠든 새, 생활은 둥지를 보여 줍니다. [선택 화면](../../design/phone-design-map/actual/nacre-2026-12-29/export-light-selected-settings.png) · [오늘 화면](../../design/phone-design-map/actual/nacre-2026-12-29/contrast-dark-T03.png)

대상 릴리스가 정해지면 실제 화면의 언어와 공지 문구를 대조하고 카탈로그에 등록한다.
