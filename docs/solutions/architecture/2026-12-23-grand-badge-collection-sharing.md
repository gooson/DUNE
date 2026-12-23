---
tags: [badge-collection, image-sharing, swiftui, imagerenderer, transferable, pagination, privacy, visual-verification]
category: architecture
date: 2026-12-23
severity: important
related_files: [DUNE/Presentation/Life/BadgeCollectionShare.swift, DUNE/Presentation/Exercise/Components/ShareImageSheet.swift, DUNE/Presentation/Shared/HeroShare/HeroSharePreview.swift, DUNETests/BadgeCollectionShareTests.swift]
related_solutions: [2026-12-21-unified-badge-collection-and-sharing, 2026-12-21-share-poster-visual-redesign]
---

# 전체 획득 배지 기념 포스터 공유

> 2026-12-23 후속 개선으로 단일 JPEG 공유를 적용했다. 현재 포스터는 동일한 원화와 각인의 수량을 합산하고, 96종을 초과하면 같은 기본 조형을 통합하며 남은 수량은 기타 배지로 표현한다. 전체 획득 수, 날짜와 QR을 유지한다. 아래 기술 설명과 검증은 최초 구현의 기록이다. 현재 구현과 검증은 [단일 이미지 공유 실제 화면](../../design/phone-design-map/actual/badge-collection-single-image-2026-12-23/index.html)에서 확인한다.

> 테마 후속 수정은 장식 포스터에 고정된 금색 배경 및 장식 대신 선택한 테마의 실제 팔레트를 적용한다. 기존 비교 검사는 작은 픽셀 차이도 성공으로 인정했으므로 시각적 변화가 약한 문제를 놓쳤다. 새 회귀 검사는 두 스타일과 두 밝기에서 12개 테마의 JPEG 배경을 표본 추출해 서로 구분되는 평균 RGB 차이를 요구한다. 실제 iPhone에서 테마 선택, 확대, 공유 및 선택 유지까지 확인했다. [테마 실제 화면](../../design/phone-design-map/actual/badge-collection-theme-2026-12-23/index.html).

## Problem

기존 컬렉션 이미지는 피드 6개, 스토리 9개의 대표 배지와 추가 개수를 표시했다. 전체 획득 원화를 함께 공유하고 싶을 때에는 실제 원화가 빠지는 배지가 있었다. 배지 수가 늘수록 사회관계망 공유 이미지의 읽을 수 있는 크기와 렌더링 메모리도 고려해야 했다.

## Solution

[Astra 승인 시안](../../design/layout-map/badge-grand-collection-share-proposal.html)을 네이티브 SwiftUI 포스터로 구현했다.

| File | Change | Reason |
|---|---|---|
| `BadgeCollectionShare.swift` | 별의 왕관, 명예의 전당, 기존 기본 포스터 및 96개 단위 결정적 배치 | 획득 원화 전체와 고정 출력 크기 |
| `ShareImageSheet.swift` | 컬렉션 스타일 선택, 페이지 탐색, 날짜·QR 기본 켜짐 및 PNG 지연 내보내기 | 설정에 맞는 미리보기와 전체 페이지 공유 |
| `HeroSharePreview.swift` | 장식 포스터의 원본 크기 스크롤 확대 | 촘촘한 배지 도안 확인 |
| `SeasonalMissionHubView.swift` | 컬렉션 진입임을 명시한 스냅샷 | 단일 획득 메달 상세와 컬렉션 포스터 모두 유지 |
| `BadgeUniverseStore.swift` | DEBUG 전용 메모리 원화 fixture | 다중 페이지 프로덕션 UI 경로를 합성 데이터로 검증 |

장식 스타일은 기존 획득 전용 스냅샷을 읽고, 한 페이지에 최대 96개의 원화를 배치한다. 피드와 스토리는 각각 1080×1350, 1080×1920이다. 페이지에는 전체 획득 수와 페이지 번호를 넣고 날짜에는 컬렉션 스냅샷 시각을 사용한다. 개인 최고 기록 수치와 원본 건강 식별자를 제외한 기존 원화 및 달성 기준을 사용한다.

`BadgeSharePNG`는 고정된 스냅샷, 스타일, 형식, 테마, 밝기, 날짜·QR 옵션과 페이지 번호를 값으로 보관한다. 미리보기는 현재 페이지 한 장만 렌더링한다. 공유 시 시스템이 요청한 PNG를 메인 액터에서 페이지별로 지연 생성하고 취소를 확인한다. 실제 공유 창에 선택한 포스터의 대표 이미지를 제공하면 썸네일과 함께 이미지 개수가 표시된다. 제목만 제공한 초기 구현에서는 시스템이 일반 텍스트 표지를 표시했다.

## Prevention

- 0개부터 여러 페이지까지 모든 획득 배지의 인덱스가 정확히 한 번 포함되는지 검증한다. 1개부터 96개까지의 각 스타일·비율에서 원화 경계와 서로의 사각형이 겹치지 않는지 확인한다.
- PNG 출력은 고정 크기와 개별 페이지 번호를 확인한다. 포스터 스타일·밝기·테마·날짜·QR 변경은 실제 출력 픽셀과 UI 제어의 선택 상태를 함께 검증한다.
- 시스템 공유 메뉴를 열어 올바른 이미지 개수와 표지를 확인한다. 테스트에서는 외부 받는 사람을 선택하지 않는다.
- 작은 화면의 원본 확대와 페이지 제어를 실제 기기별 UI에서 검증한다. 날짜와 QR을 포함하는 하단 공간을 확보한다.

## Lessons Learned

배지 도감 증가는 공유 이미지의 표시 정책과 직접 연결된다. 96개 단위 배치로 읽을 수 있는 크기를 유지하고, 전체 페이지를 동시에 미리 그리던 초기 구현을 지연 생성으로 개선했다. 실제 공유 메뉴의 표지 확인을 통해 제목만 제공하면 PNG 데이터와 별개로 시스템 미리보기가 일반 텍스트처럼 보이는 문제를 발견했다.

단위 테스트 20개가 통과했다. 1~96개 배치의 384가지 조합, 97개 이상 페이지 경계, 날짜·QR 및 테마 독립 출력, 서로 다른 페이지 PNG 전송 요청을 검증했다. iPhone 3개 및 최종 다중 페이지 재확인 1개, iPad 최초·최종 각 1개, Duo 접힘·펼침 각 1개로 UI 실행 8건이 통과했다. Duo는 외부 LCD와 내부 LCD-1 가로 방향의 실행 전후 활성 상태를 확인했다. 합성 배지 278개는 세 장으로 나뉘었으며 실제 시스템 공유 메뉴에 이미지 세 장과 포스터 썸네일이 표시됐다. 관련 UI 빌드·결과와 32장의 캡처 출처는 [L26 실제 화면 갤러리](../../design/phone-design-map/actual/grand-badge-collection-share-2026-12-23/index.html)에 보존한다.

초기 저장소 잠금 대기는 다른 전용 세션과 충돌했고, 사용자가 승인한 worktree별 실행 슬롯에서 해결했다. 검증용 XcodeGen이 없는 환경에서는 생성된 Xcode 프로젝트를 사용했고, `--no-regen` 실행기의 임시 검사 위치 조정은 작업 브랜치로 전송하지 않았다. 기존 이미지 렌더링·스냅샷·검증 규칙으로 처리할 수 있어 새 규칙은 추가하지 않는다.

경미한 품질 항목은 접힌 Duo의 긴 영문 확대 화면 제목 생략과 이미지 자체의 VoiceOver 상세 설명 보강이다. 포스터, 닫기·확대 제어 및 페이지 이동과 공유 동작은 실제 검증을 통과했다.

## 기능 공지 후보

**모은 배지를 기념 포스터로 공유하기**. Today·Activity·Wellness·Life의 배지 컬렉션 전체에서 오른쪽 상단 공유를 누르고 별의 왕관 또는 명예의 전당을 선택한다. 피드와 스토리 비율, 테마, 밝기, 날짜와 앱 QR 코드 설정을 골라 이미지를 공유할 수 있다. 배지가 많으면 동일한 메달을 획득 수로 합치고 전체 개수를 표시한 포스터 한 장을 공유한다. [최신 실제 화면 갤러리](../../design/phone-design-map/actual/badge-collection-single-image-2026-12-23/index.html)의 별의 왕관·명예의 전당 및 시스템 공유 캡처를 공지에 사용한다. 릴리스 버전은 기존 새 기능 카탈로그 편집 단계에서 결정한다.
