---
topic: whats-new-release-history
date: 2026-12-18
status: implemented
confidence: high
related_solutions: [2026-12-12-whats-new-visual-announcements, 2026-12-13-release-1.1.0-cumulative-whats-new]
---

# 새 소식 버전별 이력 분리

## 목표와 요구사항

사용자가 승인한 시안대로 1.2.0 첫 화면에는 대표 기능을 포함한 이번 변경 12개와 이전 버전 진입 버튼을 표시한다. 이전 화면의 1.1.0과 1.0.0을 각각 같은 화면에서 펼쳐 사진·제목·상세를 읽는다. 1.0.1 공지는 1.1.0에 합치고 중복 ID는 1.1.0 자료를 우선한다. 1.1.1은 기존의 1.1.0 연결을 유지한다. 상세의 버전은 실제 선택한 공지 버전이며 읽음 처리는 현재 설치 버전을 기준으로 유지한다.

## 접근

- 기존 버전별 JSON과 ID, 사진·영상·번역을 활용한다. 1.0.1의 최근 공지 7개는 모두 1.1.0의 최근 공지 32개에 포함되어 있다.
- 카탈로그에 이력 통합 관계와 각 버전의 발표 범위(all/recent)를 명시하고 관리자에서 발표 목록을 계산한다. 출시 첫 버전은 전체 21개를 표시한다. 버전 자체를 삭제하면 이전 버전 조회와 읽음 기록에 영향을 주므로 기존 1.0.1 조회는 보존한다.
- 현재 목록을 직접 구성하고 이전 버전은 네이티브 NavigationLink와 접기·펼치기 행으로 연결한다. SwiftUI의 기존 ScrollView, 이미지 카드, 상세, 테마 배경을 재사용한다.
- 승인 시안과 마지막 사용자 수정은 [화면 배치](../design/layout-map/whats-new-release-history.html)에 보존한다.

## 영향 파일

| 파일 | 변경 |
|---|---|
| DUNE/Domain/Models/WhatsNew.swift | 이력 통합 메타데이터 |
| DUNE/Data/Persistence/WhatsNewManager.swift | 현재 발표 범위, 버전 이력과 통합 |
| DUNE/Data/Resources/whats-new/catalog.json | 1.0.1 이력 통합 |
| DUNE/Presentation/WhatsNew/WhatsNewView.swift | 현재/이력 진입, 인라인 펼치기, 실제 버전 상세 |
| Shared/Resources/Localizable.xcstrings | en·ko·ja 문구 |
| DUNETests/WhatsNewManagerTests.swift, DUNEUITests/Smoke/SettingsSmokeTests.swift | 범위·통합·접힘·버전·복귀 회귀 |
| docs/design/layout-map, docs/design/phone-design-map/actual | 시안과 시뮬레이터 캡처를 기록 |

## 구현 순서와 검증 계약

1. 데이터 범위를 먼저 계산하고 1.0.1 단독 이력 제거, 중복 제거, 기존 조회 유지, 39개 기존 기능이 이력에 모두 남는지 단위 검증한다.
2. 승인 시안과 동일하게 버전 숫자·이전 버전 링크·현재 공지 수·대표 카드·나머지 컴팩트 행을 배치한다. 이전 버전 행은 인라인 펼치기, 현재/과거 기능의 상세는 동일한 View로 전달한다.
3. 기존 공지 접근 UI 테스트를 변경 경로에 맞추고 새 이력 테스트를 실행한다. iPhone·iPad·Duo 두 자세에서 현재 12개, 이전 2개 버전, 펼치기와 과거 상세, 뒤로 돌아오는 동작을 검증하고 필요한 T11/S05/S06 및 이력 화면을 촬영한다. iPhone 최대 글씨는 버전과 링크, 요약 접근성을 확인한다.
4. 확인된 단위·UI 결과와 동일 컴파일 결과를 재사용한다. 단일 전용 기기 실행과 표준 실행기, 1200초 deadline을 사용한다.

## 경계·리스크

- 이력이 없을 때 링크를 표시하지 않는다. 범위를 명시하지 않은 구 카탈로그는 기존 선택 플래그 해석을 유지하며, 첫 공개 버전의 21개는 명시적으로 모두 표시한다.
- 통합 그룹에서 동일 기능은 최신 대상의 제목·미디어를 사용하고 누락되지 않은지 검사한다.
- 접근성 큰 글씨는 버전과 이전 버전 링크를 세로로 배치하며 카드의 내용은 자연스럽게 늘어난다.
- 자동/수동 공지 진입과 읽음, 이미지 확대, 영상 상세의 기존 동작을 보존한다. 역사 상세 열기 시 현재 버전의 읽음 상태가 바뀌지 않아야 한다.

## 관련 선행 문서

- 2026-03-21 버전별 JSON 카탈로그, 2026-12-12 시각 공지, 2026-12-13 누적 공지 및 실제 화면
- 기존 시안의 1.0.1 개별 행은 사용자 후속 요청에 따라 1.1.0에 통합한다.

## 검증 결과

- 단위 테스트 19개, iPhone 4개, iPad 3개, Duo 접힘·펼침 각 2개 관련 테스트 통과. 썸네일 변경 후 iPhone·iPad 이력 및 최대 글씨 재검증도 통과했다.
- Duo 접힘의 뒤로 버튼은 별도 Toolbar에서 제공되므로 테스트 조회 경로를 수정했다. 양쪽 LCD 상태 확인과 뒤로 복귀를 검증했다.
- [기기별 실제 화면 34장](../design/phone-design-map/actual/whats-new-release-history-2026-12-18/index.html) · [해결책](../solutions/architecture/2026-12-18-whats-new-release-history.md)
