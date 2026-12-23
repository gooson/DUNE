---
tags: [release, whats-new, cumulative-catalog, fixture-media, app-store-connect, localization]
category: general
date: 2026-12-23
severity: important
related_files:
  - DUNE/Data/Resources/whats-new/catalog.json
  - DUNE/Data/Resources/whats-new/1.4.0.json
  - DUNE/DUNE.xcodeproj/project.pbxproj
  - Shared/Resources/Localizable.xcstrings
  - DUNETests/WhatsNewManagerTests.swift
  - DUNEUITests/Smoke/SettingsSmokeTests.swift
related_solutions:
  - 2026-12-18-whats-new-release-history.md
  - 2026-12-12-whats-new-visual-announcements.md
---

# 출시 카탈로그 누적 계약과 공개 화면 검증

## 문제

1.4.0의 새 공지는 8개였지만 각 버전 JSON은 전체 기능 카탈로그를 보존한다. 최신 파일에 8개만 남기면 과거 공지 목록은 조회되더라도 최신 카탈로그의 61개 기존 기능이 사라진다. 또한 영양표 기능 통합 시 검증한 DEBUG 화면에 합성 사진을 넣는 테스트 전용 버튼이 있었다. 이를 출시 공지로 그대로 사용하는 경우 실제 앱에 없는 조작을 안내한다.

## 해결

- `1.4.0.json`에는 신규 8개와 1.3.0의 61개 누적 기능을 함께 등록하며, 이전 기능의 최근 및 대표 표시만 제거한다. 과거 버전 JSON과 별칭, 통합 이력은 그대로 유지한다. `WhatsNewManagerTests`에서 69개 ID의 고유성, 최신 발표 순서, 이력별 수량과 번들 사진을 확인한다.
- 테스트 전용 버튼 없는 실제 식품 검토 화면을 사용한다. 식사, 체크인, 브리핑 이력, 수분·카페인 추이 및 반복, 습관 고정, 배지 포스터, 리그 순위에서 합성 기록의 실제 화면 18장과 원본·변환본 해시, 기기·화면·리비전 정보를 확인한다.
- XcodeGen에서 얻은 새 JSON의 프로젝트 참조와 공통 1.4.0 (1) 설정을 적용하고 생성기 버전에 따라 제거되던 기존 SDK·대상 기기·실행 경로 설정 및 scheme 변경은 보존한다. 기존 설정과 동일한 타깃을 컴파일하고 내장 앱과 확장 버전을 대조한다.
- App Store Connect iOS 1.4.0 초안을 직전 출시 유형으로 만들고 6개 언어의 새 소식만 갱신한다. 재조회한 문구의 SHA-256 및 이전 버전 메타데이터 보존, 두 버전의 Game Center 활성 상태를 확인했다. [App Store Connect 기록](../../releases/store-1.4.0/app-store-connect-verification.json).

## 재발 방지

- 최신 JSON의 고유 ID 합집합과 각 버전의 `announcementScope`를 함께 확인한다. 실제 번들의 카탈로그 및 사진 해시가 현재 소스와 일치해야 한다.
- 공개용 미디어를 축소 미리보기와 상세 화면으로 확인한다. 합성 기록의 값은 허용되며 디버그 전용 제어, 실제 개인 계정 정보, 비공개 경로는 출시 이미지에서 확인 후 제외한다.
- 시스템 언어별 문구, 기능 조건, 기존 이력, 생산 알림 진입, 확대와 닫기, 큰 글씨의 테스트를 독립 selector로 실행한다. App Store Connect 초안 상태와 실제 빌드 업로드·심사 제출 상태를 각각 확인한다.

## 검증과 교훈

20개의 `WhatsNewManagerTests` 및 `WhatsNewStoreTests`가 통과했다. 실제 시뮬레이터 번들과 Release 아카이브·배포용 IPA에 현재 JSON과 HEIC 18장이 일치하며 iOS 앱, iOS 위젯, Watch 앱, Watch 위젯에 1.4.0 (1)이 표시됐다. 배포용 IPA에서 Apple Distribution 서명과 두 앱의 Game Center entitlement를 확인했다. iPhone 14개, iPad 3개, Duo 접힘·펼침 각 2개 선택 UI 및 Duo 접힘 이력 캡처 1개 재검증이 통과했다. 원본 캡처 58장의 검증 및 서명 결과는 [출시 기록](../../releases/whats-new-media-1.4.0.md)에 보존했다. 기존 릴리스 노트를 보존하는 누적 계약과 실제 화면 출처는 이미 저장소 테스트 및 공지 작성 기준에 명시돼 있어 별도 공통 규칙 추가는 필요하지 않았다.
