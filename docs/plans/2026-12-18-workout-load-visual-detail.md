---
topic: 오늘 운동량 비주얼 카드와 통합 상세
date: 2026-12-18
status: implemented
confidence: high
related_solutions: [docs/solutions/general/2026-12-18-workout-load-integrated-card.md]
---

# 오늘 운동량 비주얼 카드와 통합 상세

## Context

사용자가 첨부한 석양·능선 그래픽과 한 개 상세 진입점의 시안을 선택했다. 앞서 배포한 두 링크를 하나의 Activity 상세로 통합한다.

## Approach

- A01에서 큰 점수와 단위, 상태, 현재 표식·권장 띠를 한 카드에 보인다. 권장 범위는 축 아래에 직접 표시한다. DUNE 테마에서 석양과 겹친 능선의 색·곡선을 구현하며 다른 테마는 기존 ScoreHeroPalette와 원화 표면을 따른다.
- 전체 카드가 명확한 하나의 상세 버튼이다. 단일 native push에서 운동별 기여(A23)와 권장 범위 근거(A22)를 함께 읽고 되돌아간다. 계산·기록 조회 및 누락 의미를 보존한다.
- 기존 DailyWorkoutLoadEvidenceView와 DailyWorkoutLoadContributionsView의 내용은 상세 안의 섹션으로 재배치한다. 큰 글씨에서는 단위/범위가 줄바꿈되고 석양 장식은 핵심 값의 읽기를 방해하지 않는다.

## Affected files

- DailyWorkoutLoadView.swift, ActivityDetailDestination.swift, ActivityView.swift
- Shared/Resources/Localizable.xcstrings (필요 문자열), DUNEUITests/Full/DailyWorkoutLoadUITests.swift
- 오늘 운동량 layout/theme map, screen inventory 및 실제 캡처 갤러리

## Verification

현재 Activity 호출 경로의 UI 테스트에서 정상, 초과·미달, 누락·조회 실패, 0건, 한국어 다크와 최대 글씨를 확인한다. iPad 및 Duo 대표 요약·통합 상세/복귀를 순차 검증하고 새 PNG·AX·수집 출처를 보존한다. Watch/visionOS 직접 소비자는 없다. 전용 시뮬레이터와 표준 runner를 사용한다. 새 기능 공지 대상은 기존 카드 재배치이므로 해당 없음.

## Risks

가로 끝값과 권장 범위 레이블이 좁은 폭·큰 글씨에서 겹치지 않도록 적응형 행을 사용한다. 부분 합계·미확인 상태에서 초과/미달을 확정하지 않는다. 전체 카드 액션은 접근성에서 한 버튼으로 읽히고 두 상세 섹션은 스크롤할 수 있어야 한다.

## Results

일반 iPhone 10/10 및 최대 글씨 검증 보완 1/1, iPad 1/1, Duo 접힘·펼침 각 1/1 통과. 마지막 근거를 온전히 표시하도록 테스트를 보완한 후 네 기기의 대표 selector도 각 1/1 통과(d23ae2f45). [실제 화면 27장과 접근성·활성 패널 증거](../design/phone-design-map/actual/workout-load-visual-detail-2026-12-18/index.html).
