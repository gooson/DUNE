---
tags: [swiftui, activity, workout-load, adaptive-layout, dynamic-type, canvas, navigation, accessibility, duo, ui-test]
category: general
date: 2026-12-18
severity: minor
related_files:
  - DUNE/Presentation/Activity/DailyWorkoutLoadView.swift
  - DUNE/Presentation/Activity/ActivityDetailDestination.swift
  - DUNEUITests/Full/DailyWorkoutLoadUITests.swift
related_solutions:
  - docs/solutions/general/2026-12-18-workout-load-integrated-card.md
  - docs/solutions/architecture/2026-12-12-today-workout-load-coverage.md
---

# 오늘 운동량 석양·능선 카드와 통합 상세

## Problem

사용자가 첨부한 원래 시안은 석양·능선 그래픽과 카드 전체의 단일 상세 진입이었다. 기존 구현에서는 카드 하단의 두 링크가 계속 공간을 차지하고 상세도 두 목적지로 나뉘었다. 정정 선택에 맞춰 화면 위계와 진입 구조를 변경했다.

## Solution

- `DailyWorkoutLoadView`의 전체 카드를 하나의 NavigationLink로 구성했다. DUNE은 Canvas로 석양·능선을 그리며 다른 테마는 해당 ScoreHeroPalette 표면을 따른다. 점수와 단위, 상태 문구, 현재 누적 표시, 패턴 권장 띠와 축 아래 레이블을 분리 배치한다.
- `ActivityDetailDestination.workoutLoadDetail`과 `DailyWorkoutLoadDetailView`에서 A23 운동별 기여와 A22 권장 범위 근거를 한 스크롤에 표시한다. 운동량 집계·권장 계산과 불완전 기록 상태는 기존 계약을 유지한다.
- `DailyWorkoutLoadUITests`는 정상 합계와 초과·미달, 0건, 부분 합계, 기준선 대기, 강도 누락, 조회 실패, 한국어 다크와 최대 글씨에서 단일 카드의 접근성, 상세 진입 및 복귀를 검증한다.

## Prevention

- 승인 시안의 이미지와 동작을 계획서에 함께 연결한다. 카드 내부의 시각적 계층과 상세 진입 위치를 실제 캡처에서 확인한다.
- 차트의 권장 구간 레이블은 실제 범위 위치 가까이에 표시하되, 끝값과 충돌할 때 가독성 있는 위치로 제한하고 큰 글씨에서는 독립 행으로 배치한다.
- 최대 글씨의 긴 카드가 화면과 탭 바에서 모두 보이는지 스크롤한 다음 캡처한다. 검토에서 발견한 가시성 문제는 `revealFullyVisible` 검사로 확인했다.
- Duo는 전용 기기의 활성 패널 읽기와 직접 캡처로 접힘·펼침을 증명한다.

## Verification

- iPhone 관련 UI 테스트 10/10 통과(16c32800e), 최대 글씨 카드 전체 표시 보완 1/1 통과(d86d898f7).
- iPad 1/1 및 Duo LCD 접힘·LCD-1 펼침 각 1/1 통과(d86d898f7). 근거 마지막 항목을 실제 화면에서 읽도록 보완한 후 네 프로필에서 대표 selector 각 1/1 통과(d23ae2f45). Duo 재검증은 최초 hinge 요청 직후 활성 패널 불일치로 테스트 시작 전 중단했고, 단일 활성 패널을 최대 20초 확인하도록 수정 후 통과했다.
- [실제 화면 디자인맵 27장 및 접근성·기기별 검증 출처](../../design/phone-design-map/actual/workout-load-visual-detail-2026-12-18/index.html). [레이아웃 계약](../../design/layout-map/today-workout-load.md).
- 공개된 기존 운동량 카드의 표현과 상세 진입 구조를 변경한 작업으로, 새 기능 공지 대상은 해당 없음.

## Lessons Learned

카드 전체를 한 진입점으로 설계하면 요약 화면의 정보 우선순위를 유지하면서 관련된 근거를 한 맥락에서 읽을 수 있다. 시안의 그래픽과 레이블을 포함한 실제 화면, 접근성 계층, 상세 동작을 함께 검증한다.
