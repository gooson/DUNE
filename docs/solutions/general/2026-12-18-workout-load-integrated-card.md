---
tags: [swiftui, activity, workout-load, adaptive-layout, dynamic-type, duo, localization, ui-test]
category: general
date: 2026-12-18
severity: minor
related_files:
  - DUNE/Presentation/Activity/DailyWorkoutLoadView.swift
  - DUNE/App/DailyWorkoutLoadFixture.swift
  - DUNEUITests/Full/DailyWorkoutLoadUITests.swift
  - Shared/Resources/Localizable.xcstrings
related_solutions:
  - docs/solutions/architecture/2026-12-12-today-workout-load-coverage.md
---

# 오늘 운동량 카드 통합과 적응형 상세 링크

## Problem

A01 오늘 운동량의 점수·권장 범위와 두 상세 메뉴가 서로 다른 카드에 있어 사용자가 운동량을 읽은 뒤 별도 섹션을 탐색해야 했다. 같은 카드에서 값을 해석하고 A22·A23으로 바로 이동하는 A안을 선택했다.

## Solution

| 파일 | 변경 |
|---|---|
| DailyWorkoutLoadView.swift | 점수/권장 범위를 나란히 표시하고 상태와 눈금 아래에 두 개의 독립 NavigationLink를 배치한다. ViewThatFits 및 접근성 글씨 크기에서 세로 배치를 사용한다. |
| DailyWorkoutLoadView.swift, Localizable.xcstrings | 관측된 완전 합계의 범위 상·하한과의 차이를 부하 점수 단위로 표시한다. 다른 조회 및 산출 상태는 기존 상태 표현을 유지한다. |
| DailyWorkoutLoadFixture.swift, DailyWorkoutLoadUITests.swift | 합성 운동 기록으로 정상, 초과, 미달, 기록 부족, 강도 누락, 0건, 부분 합계, 조회 실패, 한국어 다크·최대 글씨 및 두 독립 진입·복귀를 검증한다. |

점수는 기존 `WorkoutLoadDisplay.points`와 `ScoreHeroPalette`를 사용한다. 누적 선과 빗금 권장 범위를 같은 축에서 구별하고 카드 하단 선택 영역을 44pt 이상으로 유지한다. A22·A23의 목적지와 상세 내용은 기존 Activity 내비게이션을 사용한다.

## Prevention

- 전체 창 폭에는 Duo 측면 레일이 포함될 수 있다. 실제 카드 내부에서 두 링크의 프레임과 최소 높이를 확인하고, 가로일 때 x축에서 겹치지 않으며 세로일 때 y축에서 겹치지 않는지 검사한다. 글자 크기가 커지면 세로 배치를 확인한다.
- 상태 문구의 숫자 자체가 갖는 의미를 단위와 같이 읽을 수 있게 현지화한다. 미수신·부분 합계가 권장 범위 계산 완료 상태처럼 보이지 않게 한다.
- 실제 앱 캡처는 합성 기록을 사용하고 A01·A22·A23 및 기기별 활성 패널의 증거를 기록한다.

## Verification

- iPhone Full 계획에서 관련 클래스 9/9 통과(`cc0153809`), 한국어 다크와 최대 글씨·누락 상태 보완 후 관련 4/4 통과(`9c8e482d9`). iPad의 대표 selector 1/1 통과(`9c8e482d9`).
- Duo LCD-1 펼침 1/1 통과(`9c8e482d9`). 접힘 초기 검사는 전체 466pt 창의 레일을 고려하지 않은 가로 배치 assertion에서 실패했다. 실제 카드 안은 318pt, 두 버튼 높이 44pt, 위치 y497·542였다. 적응형 프레임 검증으로 고친 뒤 LCD 접힘 1/1 통과(`c8c0cece0`). 앱 소스는 이 기간 동일했다.
- iPhone 초기 실행은 XcodeGen PATH 오류로 시작 전 중단됐고 기존 2.45.4 바이너리 경로 확인 후 성공했다. iPad 초기 실행은 공유 잠금 대기 60초에서 중단됐고 실측 잠금 해제 뒤 성공했다.
- [실제 화면 디자인맵 26장, AX·출처·기기별 검증](../../design/phone-design-map/actual/workout-load-integrated-2026-12-18/index.html). [승인된 화면 배치](../../design/layout-map/today-workout-load.md). 카탈로그 format/manual 검사 통과, 테마 맵 재생성 및 검사 통과.
- 새 기능 공지 대상은 기존 카드 재배치이므로 해당 없음. 관련 TODO 없음. 위 검사 원칙은 이번 solution에서 검색 가능한 형태로 남긴다.

## Lessons Learned

ViewThatFits의 판단은 전체 창과 기기 명칭보다 실제로 제안받은 내부 공간에 의존한다. Duo의 상태 전환은 디스플레이 활성 여부와 native PNG에서 확인하고, 큰 글씨의 긴 카드에서는 위쪽 지표와 아래쪽 행동을 각각 스크롤해 확인한다.
