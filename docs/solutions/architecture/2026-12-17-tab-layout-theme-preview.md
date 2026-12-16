---
tags: [swiftui, tabview, navigation, settings, theme-preview, accessibility, duo]
category: architecture
date: 2026-12-17
severity: important
related_files:
  - DUNE/App/ContentView.swift
  - DUNE/App/TabLayout.swift
  - DUNE/Presentation/Settings/SettingsView.swift
  - DUNE/Presentation/Settings/Components/ThemePickerSection.swift
related_solutions:
  - docs/solutions/architecture/2026-02-27-tabbar-tint-ios26-sidebaradaptable.md
  - docs/solutions/architecture/2026-03-08-tab-scoped-notification-push-preserves-navigation-bar.md
---

# 탭 표시 설정과 화면 이동을 함께 지원하기

## Problem

사용자가 탭을 숨겨도 그 화면의 건강·운동 기록은 설정과 위젯에서 계속 열려야 한다. 탭을 네이티브 탭 목록에서만 빼면 기존 라우터가 더 이상 선택할 수 없는 슬롯에 도착할 수 있다. 설정의 테마 미리보기는 이전에 Today 한 화면만 보여줬다.

## Solution

| 변경 | 동작 |
|---|---|
| TabLayout | Today로 시작하는 유효한 고유 탭 순서를 기기 설정 하나에 저장한다. 첫 실행과 유효하지 않은 값은 기본 배치를 사용한다. |
| ContentView | 네이티브 TabView는 표시할 탭만 구성한다. 숨긴 목적지를 명시적으로 열 때 고정 슬롯에 원래 화면과 NavigationPath를 연결하고, 그 화면에서 Today로 직접 복귀할 수 있다. |
| Settings | 숨김·이동·기본 복원은 편집 중에만 반영된다. 저장으로 활성 탭이 숨겨지면 Today를 열고, 실행 취소는 이전 배치와 활성 탭으로 복귀한다. |
| 테마 | 밝기, 샘플 탭과 상세 선택은 미리보기 상태다. 적용 시 기존 테마 저장 키만 바꾸고 Today를 연다. 설정 검색으로 들어온 경우 기존 갤러리 복귀를 사용한다. |

Undo는 현재 저장 값이 해당 편집의 저장 결과와 일치할 때만 이전 값을 적용한다. 위젯·알림은 각 화면의 기존 경로를 거친다.

## Prevention

- 탭 표시 목록이 달라질 때 사용하는 중인 탭의 숨김, 모든 선택 탭 숨김, Undo, 기본 복원, 숨긴 위젯 상세를 함께 확인한다.
- 접근성 식별자는 버튼 또는 정적인 제목에 건다. 여러 버튼을 포함한 상위 뷰에 같은 식별자를 지정하면 하위 식별자가 덮일 수 있다.
- 설정 화면이 두 열일 때는 현재 상세 화면의 스크롤 뷰를 지정한다. 네이티브 탭은 기기별 식별자 차이가 있어 고정된 탭 이름도 함께 확인한다.

## Lessons Learned

시뮬레이터 이름과 하드웨어 유형은 서로 다를 수 있다. 실행 전 유형을 확인하고, Duo에서는 테스트 전후의 활성 LCD와 실제 픽셀을 대조한다. XCTest 첨부가 검은 화면이면 체크포인트에서 SimCtl로 활성 디스플레이를 직접 캡처한다.

## 확인 경로와 새 기능 공지

공지 후보는 탭 편집과 확장 테마 미리보기다. 각 탭의 도구막대에서 **설정 → 탭 편집** 또는 **설정 → 테마 변경**으로 시작한다. 공지 문구는 “자주 쓰는 탭을 원하는 순서로 놓고, 테마가 각 탭과 상세에서 어떻게 보이는지 미리 확인하세요.”를 사용한다.

[실제 화면과 원본 출처](../../design/phone-design-map/actual/tab-theme-preferences-2026-12-16/index.html) · [변경 화면 배치](../../design/layout-map/tab-theme-preferences.md)
