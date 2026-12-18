---
topic: 오늘 운동량 카드 통합
date: 2026-12-18
status: implemented
confidence: high
related_solutions: [docs/solutions/architecture/2026-12-12-today-workout-load-coverage.md]
related_brainstorms: []
---

# 오늘 운동량 카드 통합

## Context

Astra 비교 시안에서 사용자가 A안을 승인했다. Activity의 오늘 운동량과 두 독립 상세 진입이 두 카드에 나뉘는 문제를 개선한다. 기존 A22 권장 범위 근거, A23 운동별 기여는 각각 바로 열 수 있어야 한다.

## Requirements / Approach

- A01 카드의 누적 점수와 권장 범위를 같은 행에 배치하고 점수 및 현재 상태를 강조한다. 좁은 화면과 큰 글씨에서는 수직으로 배치한다.
- 한 축에서 누적 표시와 권장 띠를 패턴·표식으로 구분하고 축의 양 끝과 범위 값을 읽을 수 있게 한다. 범례의 반복 문구를 줄인다.
- 두 진입을 동일 카드 하단에 두고 가로 배치가 읽히지 않으면 세로로 배치한다. 각각 최소 44pt 터치 영역과 기존 접근성 ID를 유지한다.
- 관측된 완전 합계와 권장 범위가 있을 때만 상·하한과의 차이를 표시한다. 로딩, 부분 합계, 범위 대기, 기록 없음, 실패의 기존 의미를 유지한다.
- 상세의 산출·데이터 소스와 NavigationLink 목적지는 유지한다. 테마 기반 ScoreHeroPalette를 활용한다. 별도 상세 하나로 통합하는 B안은 사용자 선택 범위 밖이다.

## Affected files

| File | Change |
|---|---|
| DUNE/Presentation/Activity/DailyWorkoutLoadView.swift | A01 카드 레이아웃, 상태 설명, 표식 및 링크 |
| Shared/Resources/Localizable.xcstrings | 관측된 초과·미달 차이 문구 en/ko/ja |
| DUNE/App/DailyWorkoutLoadFixture.swift | Debug 합성 상·하한 상태 |
| DUNEUITests/Full/DailyWorkoutLoadUITests.swift | 직접 진입, 경계 상태, 큰 글씨, 캡처 |
| docs/design/layout-map/today-workout-load.md | 승인된 A안 배치 및 접근성 상태 |
| docs/design/phone-design-map/actual/ | A01 네 기기 새 캡처와 출처, 포털 |

## Implementation Steps

1. 기존 A01·A22·A23 및 테마 실제 화면을 대조하고 레이아웃 맵에 A안 계약을 반영한다.
2. 카드 하나에 표시/링크를 배치하고 좁은 폭에서 적응하도록 한다. 상태 차이의 경계값은 기존 점수 포매터를 사용한다. 문자열 카탈로그를 포맷하고 검사한다.
3. 관련 시드 UI selector를 실행해 기본 및 최대 글씨, 누락과 정상/상·하한 경계, 두 독립 경로의 진입·복귀를 검증한다. 화면 A01을 직접 캡처한다.
4. iPad와 Duo 접힘·펼침은 같은 대표 시나리오로 두 메뉴와 A01 캡처를 검증한다. 실제 화면 가시성을 검토하고 새 갤러리와 통합 포털을 동기화한다.

## Edge Cases / Risks

- 긴 영어·일본어, 한국어 최대 글씨, 좁은 폭: ViewThatFits / 큰 글씨 세로 배치, 줄바꿈, 터치 영역.
- 관측한 0, 미수신, 부분 합계, 범위 부족, 실패: 기존 상태 및 숫자 계약을 보존한다. 극소 차이는 기존 '<0.1' 포매터를 유지한다.
- 색만으로 상태를 전달하지 않게 텍스트와 패턴을 유지한다. 두 상세 링크를 각각 직접 열 수 있어야 한다.
- Debug fixture의 데이터만 캡처하며 사용자 사진의 값/데이터는 저장소에 추가하지 않는다.

## Testing strategy

- 앱 계산식 변경 없음: 기존 상태 분기와 사용자 경로를 DailyWorkoutLoadUITests로 검증한다. iPhone에서 해당 클래스, iPad와 Duo 두 자세에서 대표 ready selector만 실행한다. Watch/visionOS 등 소비자는 없는지 심볼 검색으로 확인한다.
- 표준 scripts/test-ui.sh, worktree-owned simulators, 1200초 실행 예산, 순차 실행; UI 실행으로 같은 앱의 컴파일을 증명하며 별도 중복 build는 생략한다. 문자열 카탈로그 포맷 및 manual 상태 검증 포함.
- 실화면 A01 기본/누락/초과/미달/최대 글씨 및 4가지 기기 형태의 ready를 캡처한다. A22/A23 내용은 해당 흐름에서 직접 진입하여 확인한다. 현재 기능의 재배치로 별도 새 기능 공지 대상은 아니다.

## Confidence Assessment

높음. 기존 목적지·서비스·팔레트를 재사용하는 제한된 Presentation 변경이다. 실제 레이아웃과 현지화는 기기별 UI 검증에서 확인한다.
