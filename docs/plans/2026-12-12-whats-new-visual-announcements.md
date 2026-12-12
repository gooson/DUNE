---
topic: 새 기능 공지
date: 2026-12-12
status: approved
confidence: medium
related_solutions: [2026-03-21-whats-new-per-version-json-restructure, 2026-11-07-whats-new-s05, 2026-11-07-whats-new-detail-s06]
related_brainstorms: [2026-03-21-whats-new-restructure]
---

# 새 기능 공지 시안의 네이티브 구현 계획

공개 1.0.0 카탈로그의 17개 항목에 연결된 캡처가 없다. [검토한 시안](../design/layout-map/whats-new-visual-proposal.html)의 큰 대표 화면, 결과 중심 제목, 단계별 캡처와 원화 영상, 실제 시작 경로를 S05 목록과 S06 상세에 적용한다.

## 요구사항과 선택

- 현재 소스에서 확인한 붉은 호흡, 계단 층수, Watch 휴식 조절, 하루 타임라인 4개를 공지에 소개한다. 컨디션 점수와 야외 경로도 시안의 캡처 방식으로 보강한다. 기존 17개 기능 ID, 읽음과 표시 버전, 자동 표시 및 수동 진입을 보존한다.
- 버전별 JSON에 선택적 미디어와 대표 여부를 둔다. 기존 단일 이미지 또는 아이콘 자료도 계속 읽힌다. 실제 앱 캡처를 편집용 에셋에 저장하고 원본과 캡션을 추적한다.
- 영상은 앱에 이미 들어가는 무음 붉은 호흡 원화를 재사용한다. 사용자가 열었을 때만 재생 UI를 구성하고 페이지를 벗어나면 정지한다. [AVKit VideoPlayer](https://developer.apple.com/documentation/avkit/videoplayer)
- SwiftUI와 로컬 리소스를 사용한다. HTML 임베드는 기존 네이티브 탐색과 접근성 동작을 별도로 재구현해야 하고, 원격 미디어는 오프라인 공지의 실패 범위를 키운다.

## 영향 파일

| 위치 | 변경 |
| --- | --- |
| DUNE/Domain/Models/WhatsNew.swift, DUNE/Data/Resources/whats-new/1.0.0.json | 미디어, 대표 기능, 영상 메타데이터 |
| DUNE/Presentation/WhatsNew/ 및 Assets.xcassets/WhatsNew | 대표 카드, 캡처 목록과 상세, 선택 재생 |
| Shared/Resources/Localizable.xcstrings | 영어·한국어·일본어 공지 문구 |
| DUNETests/WhatsNewManagerTests.swift, SettingsSmokeTests.swift의 WhatsNewVisualAuditTests | 기존 디코딩, 새 카탈로그와 미디어, 실제 진입 및 사진 단계 |
| docs/design/layout-map, docs/design/phone-design-map/actual | S05·S06 배치 기준과 영향 기기의 새 화면 |
| AGENTS.md, docs/releases 및 docs/solutions | 기능마다 자료를 준비하고 릴리스에서 검수하는 규칙과 이력 |

## 구현 순서

1. S05/S06 현행 레이아웃 맵에서 승인 시안을 연결한다. 캡처 파일을 합성 기록과 대조해 6개 기능의 대표 장면과 필요한 단계를 구성한다.
2. 선택 필드가 없는 JSON과 없는 리소스를 안전하게 표시한다. 대표 기능은 한 번만 보여주고 목록의 나머지 섹션과 경로를 유지한다.
3. 각 기능의 제목·요약·행동·전제 조건을 실제 동작과 맞추고 색과 큰 글씨 배치를 검증한다.
4. 새 공지의 캡처·누락 상태·문구·번역 검수를 릴리스 규칙에 연결하고 활성 카탈로그에 구조 검사를 적용한다.

## 테스트와 종료 조건

- WhatsNewManagerTests의 기존/신규 JSON 파싱과 실제 앱 번들의 이미지·영상 자원 검사. format-xcstrings.swift --check --check-manual을 수정 전후와 Xcode 실행 뒤 사용한다.
- iPhone 전용 시뮬레이터에서 WhatsNewVisualAuditTests의 수동/자동/MAX 흐름과 대표 기능 영상·단계 검사를 실행한다. iPad 및 Duo 접힘·펼침은 대표 기능과 목록의 실제 읽기 상태만 캡처한다. 각 플랫폼의 동일 컴파일은 재사용하며 Watch 화면은 변경 범위에 없다.
- UI는 한 번에 한 표준 실행기, attempt당 1200초, 실제 원인 교정 뒤 한 번 재시도. unit은 1200초 명령 deadline. 앱과 리소스에 영향 없는 단계에서 전체 회귀나 별도 재빌드를 반복하지 않는다.
- 화면 출처를 확인할 수 없거나 렌더링·선택 재생·기존 흐름이 실패하면 영향 기기와 정확한 증거를 기록하고 필수 UI 게이트를 열어 둔다.

## 경계와 위험

- 미디어가 없거나 누락된 자료도 기존 기능 제목·요약·경로에 접근한다. 구 버전 JSON의 선택 필드는 이전 형식 그대로 동작한다.
- 캡처 원본의 경고가 대표 이미지를 가리면 관련 영역만 자르고 캡처 원본의 출처를 기록한다. 영어 UI가 담긴 자료에는 세 언어로 캡션을 제공한다.
- 읽음 상태, 앱 버전, 앱 심사 상태는 이번 작업에서 별도 변경하지 않는다. 앱 UI 적용과 실제 배포는 리포지토리 머지 결과와 구분한다.
