---
tags: [whats-new, release-history, catalog, swiftui, navigation, localization, accessibility]
category: architecture
date: 2026-12-18
severity: important
related_files:
  - DUNE/Data/Persistence/WhatsNewManager.swift
  - DUNE/Domain/Models/WhatsNew.swift
  - DUNE/Data/Resources/whats-new/catalog.json
  - DUNE/Presentation/WhatsNew/WhatsNewView.swift
  - DUNETests/WhatsNewManagerTests.swift
  - DUNEUITests/Smoke/SettingsSmokeTests.swift
related_solutions:
  - 2026-12-12-whats-new-visual-announcements.md
  - 2026-12-13-release-1.1.0-cumulative-whats-new.md
---

# 새 소식을 발표 버전별로 탐색하기

## 문제

1.2.0의 누적 JSON에 51개 기능이 있었다. 기존 화면은 대표 카드를 제외한 기능을 최근 업데이트와 영역별 섹션으로 나열했고, 어느 버전에서 발표된 기능인지 찾기 어려웠다. 모든 상세에 현재 화면의 1.2.0 버전이 전달되는 구조였다. 사용자는 이번 버전에서 변경한 기능과 지난 버전의 공지를 분리하고 1.0.1의 공지를 1.1.0에 포함해 달라고 했다.

## 해결

| 변경 | 적용 |
|---|---|
| 발표 범위 | `catalog.json`의 선택적 `announcementScope`로 첫 공개 버전은 `all`, 이후 버전은 `recent`를 지정한다. 카탈로그를 읽는 다른 호출자는 기존 누적 데이터와 버전 조회를 계속 사용한다. |
| 이력 통합 | `historyConsolidations`에서 1.0.1을 1.1.0에 연결한다. ID가 겹치면 1.1.0 자료를 우선하고, 하나의 그룹에서 중복을 제거한다. 1.1.1의 기존 버전 별칭도 표시한다. |
| 화면 | 1.2.0에는 현재 발표 12개를 표시하고, `Previous Versions` 링크로 1.1.0의 32개와 1.0.0의 21개를 이동해 펼친다. 현재와 이전 상세는 같은 구성 요소로 열되 실제 발표 버전을 전달한다. |
| 접근성 | 큰 글씨는 세로로 쌓고, 접기 버튼의 버전·공지 수·현재 상태를 접근성 이름과 값으로 제공한다. 동작 줄이기 설정을 따르며 가로 원본은 세로 대안이나 전체 맞춤으로 보여준다. |

## 재발 방지

- 발표용 데이터와 누적 카탈로그를 구분하고 직접 조회, 자료 수, 중복 없는 ID 목록, 누적 ID 전체의 보존을 함께 검사한다. 출시 첫 버전의 발표 범위를 명시한다.
- 공지 상세의 배지가 전달된 버전과 일치하며 뒤로 돌아온 뒤 그룹의 펼침 상태가 유지되는지 확인한다.
- 실제 기기 형태에 따라 네이티브 뒤로 버튼이 NavigationBar 내부 또는 별도 Toolbar에 존재한다. 화면 접근성 트리를 읽어 고유한 `BackButton`을 조회하고 복귀 대상 화면을 단정한다.
- 큰 글씨 및 가로 미디어를 실제 화면에서 확인한다. 현재와 과거 공지에 같은 기능 ID가 있을 수 있으므로 현재 화면의 목록 수와 단위 테스트의 정확한 ID 집합을 함께 검증한다.

## 검증

- `WhatsNewManagerTests` 19개 통과. 12개 현재 기능과 32개·21개 지난 공지의 ID 합집합 51개가 누적 목록과 일치하며, 각 그룹에서 중복이 없고 기존 별칭 조회가 유지된다.
- iPhone 17에서 4개, iPad Pro 13형(M5)에서 3개 UI 테스트가 통과했다. 썸네일 보정 후 두 기기의 이력 및 최대 글씨 2개씩도 통과했다. 기존 사진 확대·영상 경로는 초기 검증에서 확인했다.
- Duo 접힘에서는 알림함 진입 테스트가 먼저 통과했고, 별도 Toolbar의 뒤로 버튼을 조회하도록 테스트를 수정한 후 이력 테스트도 통과했다. 펼침에서는 두 테스트가 모두 통과했다. 접힘/펼침 실행 전후 활성 LCD는 각각 `LCD` 1398×2034, `LCD-1` 2007×2853이었다.
- 실제 시뮬레이터 화면 34장의 파일 해시와 원본 테스트를 기록했다. 최종 앱 소스는 `e1a42c650`; 이후 `a9fe86e25`는 테스트 선택자만 변경한다. 세 언어의 새 문자열, 문자열 카탈로그 포맷, diff 검사가 통과했다. 리뷰에서 P1/P2는 모두 해결했다. 화면 밖 행의 부재 검증은 정확한 단위 테스트 ID 집합과 화면의 공지 수로 보완했다.

설계 시안과 실제 화면은 [승인 화면 배치](../../design/layout-map/whats-new-release-history.html), [기기별 실제 화면](../../design/phone-design-map/actual/whats-new-release-history-2026-12-18/index.html)에 있다. 별도의 공통 코딩 규칙 변경이 필요한 사례는 발견하지 않았다.
