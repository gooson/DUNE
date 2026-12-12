---
topic: Today Energy Bank
date: 2026-12-13
status: approved
confidence: medium
related_solutions:
  - docs/solutions/architecture/2026-12-06-today-timeline.md
  - docs/solutions/healthkit/2026-12-05-wellness-sleep-source-intervals.md
  - docs/solutions/architecture/2026-12-12-today-workout-load-coverage.md
related_brainstorms: []
---

# Today 에너지 잔량

## Context

원격 main의 `edccf0e10f3983cea5a55b2895ebf32e15e18a17`에 기준을 둔다. 승인된 iPhone 세로 시안에 따라 컨디션 바로 다음에 에너지 잔량을 둔다. 잔량 숫자 왼쪽과 금빛 배터리·마지막 추정 시각 오른쪽을 상세에서도 반복한다.

## Requirements and Approach

- 기존 Today 타임라인의 날짜, 운동 중복 제거, 수면 세션, 원본 탐색을 공유한다. 상세에서만 제한된 날짜 범위의 HRV 표본을 조회한다. HealthKit을 쓸 수 없거나 부분 수신일 때 확인된 항목은 유지한다. 새 권한·보관·전송을 추가하지 않는다. 빈 조회는 접근 거부를 확정할 수 없다. [Apple HealthKit 권한 문서](https://developer.apple.com/documentation/healthkit/authorizing-access-to-health-data)
- 운영 앱에서 검증되지 않은 에너지 잔량 모델을 숨긴다. 배터리 윤곽과 계산 미제공 상태, 실제 기록의 공통 시간축, 선택 구간, 입력 상태와 원본 탐색을 제공한다. 숫자, 마지막 추정 시각, 끊긴 추정 흐름은 Debug 합성 테스트 자료에서 검증한다.
- 기존 컨디션·누적 스트레스·운동량을 재표시하는 대안은 시간 범위와 의미가 달라 제외한다. 출시용 모델은 입력 조합, 누락/오래된 표본의 처리, 개인 기준과 타당성을 별도로 검증해야 한다.

## Affected Files

| 파일 | 변경 |
|---|---|
| DUNE/Presentation/Dashboard/DashboardView.swift, TodayTimelineView.swift, TodayTimeline.swift | Today 진입과 공용 입력·원본 |
| DUNE/Presentation/Dashboard/TodayEnergy*.swift | 시간 범위, 구간 선택, 상태와 표현 |
| Shared/Resources/Localizable.xcstrings | en/ko/ja |
| DUNETests, DUNEUITests | 경계와 렌더링·복귀 |
| docs/design/layout-map, docs/design/phone-design-map | 배치 계약과 실제 캡처 |

## Implementation Steps

1. 배치 맵에서 흐름과 기존 Today 내 위치를 확정한다.
2. 날짜별 공유 입력, 전날 밤/자정의 공통 축, 기록 탐색을 연결한다.
3. SwiftUI 화면과 번역, Debug 예시, 단위·UI 검사를 작성한다.
4. 관련 검증만 실행해 영향 화면의 실제 캡처를 등록한다.

## Edge Cases and Risks

날짜는 Calendar가 정한 실제 경계를 사용한다. 오늘의 미래 기록은 제외한다. 시각 없는 미러 합계는 원본에만 보이고 그래프에 임의 시각을 그리지 않는다. 훈련 기록이나 센서 수신 여부는 잔량 변화의 인과적 기여로 표현하지 않는다. 빈 입력을 0%로 표시하지 않는다.

## Testing Strategy

대상 검사로 `scripts/test-unit.sh --ios-only --only-testing DUNETests/TodayEnergyTests`와 `scripts/test-ui.sh --only-testing DUNEUITests/TodayEnergyUITests`를 실행한다. 공용 Today 투영 변경은 타임라인 단위 검사로 확인한다. UI는 전용 기기의 iPhone을 우선하고 영향받는 너비의 지정 캡처를 수집한다. 실행기 deadline은 1200초다. XcodeGen 및 카탈로그 변경 전후 검사, `scripts/plan-ui-tests.py --base main`을 실행한다. 로컬 전체 회귀는 범위 밖이다.
