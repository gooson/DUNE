---
topic: Integrated nightly sleep and bedtime planning
date: 2026-12-13
status: implemented
confidence: medium
related_solutions:
  - docs/solutions/healthkit/2026-12-05-wellness-sleep-source-intervals.md
  - docs/solutions/general/2026-03-12-bedtime-reminder-post-auth-refresh.md
related_brainstorms:
  - docs/brainstorms/2026-03-28-sleep-analysis-enhancement.md
---

# 지난밤 수면과 오늘 밤 계획

## Context

Wellness의 최근 수면과 기존 수면 지표 상세, 수면 부채, 수면 질 예측의 역할을 보존한다. 승인한 흐름은 최근 수면에서 지난밤 구간을 읽고, 오늘 밤 계획으로 이어져 목표와 이번 밤 알림을 조정하는 것이다. 기준은 GitHub main의 `b3ef81ac962894e831df4dd821910511cd5b5de8`이다.

## Requirements and approach

- 최근 수면에서 지난밤 상세와 오늘 밤 계획을 각각 연다. 지난밤에서 계획으로 이동하면 뒤로 가기로 돌아온다. 기존 수면 지표·예측 상세 및 설정 경로도 유지한다.
- 수면 단계 조회의 날짜 경계와 출처 중복 결정을 공유한다. 도메인 표시용 구간은 일자와 채택된 출처를 유지한다. 수면·각성·미분류·기록 공백 시간을 통일된 구간으로 합산한다. 차트·텍스트 메뉴로 같은 구간을 선택한다.
- 필요한 수면 시간은 사용자가 계획에 입력한 목표로 표시한다. 기본값은 앱에서 편집 가능한 계획 시작값이다. 최근 수면과 기존 부채 분석을 맥락으로 읽되, 승인된 신뢰 가능한 개인별 산식이 생기기 전까지 개인별 건강 권고를 계산하지 않는다.
- 캘린더 날짜가 포함된 취침, 준비 알림, 기상 목표를 제공한다. 한 번의 계획 알림은 현재 평균 취침 알림, Watch 알림과 별도 요청이다. 기존 알림은 설정에서 계속 관리한다. 현재 시간보다 이전인 요청은 상태를 표시하고 예약하지 않는다.
- 기존 수면 지표에 모든 계획 제어를 혼합하는 방식은 기존 기간 탐색 및 예측 모델의 의미를 바꾸므로 최근 수면에서 별도의 작은 푸시 경로를 제공한다.

## Affected files

| Files | Responsibility |
|---|---|
| `Domain/Models/HealthMetric.swift`, `Data/HealthKit/SleepQueryService.swift`, 수면 타임라인 모델 | 채택 구간 출처와 타임라인 경계 |
| 수면 계획 모델, `Data/Services` 알림 서비스 | 달력 계산, 기본/개인 목표와 이번 밤의 예약 확인 |
| `WellnessView`, `WellnessSleepSummaryCard`, `Presentation/Sleep` | 진입, 단계 선택, 계획과 편집/권한 상태 |
| iOS Shared 카탈로그, DUNETests, DUNEUITests, DEBUG fixture | en/ko/ja, 재현 가능한 분기와 실제 화면 증거 |
| layout-map, phone-design-map, theme-map, 릴리스 노트, solutions | 배치·테마 기준과 실제 화면 증거, 구현 기록 |

## Implementation steps

1. 레이아웃 기준을 연결하고 저작한 테마 시안과 실제 화면 맵의 출처를 함께 기록한다.
2. 기존 SleepQueryService의 구간과 채택 출처를 재사용한다. 선택 구간의 통합 집계를 테스트한다. 수면 조회 오류·단계 미수신·미분류와 각성의 표현을 확인한다.
3. 기상 목표, 수면 목표, 준비 간격을 수정할 수 있게 하고 실제 알림 요청 시각·권한·실패 상태를 읽는다. 기본/개인 상태와 자정 전후 시각, 기한 지난 요청을 단위 테스트한다.
4. Wellness → 지난밤 → 구간 → 오늘 밤 → 편집 저장과 복귀를 UI에서 실행한다. 권한 실패/기록 부족은 합성 시나리오로 고정한다. 영향 기기에서 새 PNG와 접근성 식별자를 실제 맵에 등록한다.
5. 소스 변경으로 공지할 사용자 기능이다. 시작 경로와 실제 합성 데이터 캡처를 릴리스 초안에 연결한다. 기존 수면 예측 점수·부채 회복 예측·Watch 동작은 유지한다.

## Edge cases and risks

| Case | Handling |
|---|---|
| 겹친 샘플·가까운 시각의 여러 기기 | 채택 출처를 보존하고 표시 구간은 중복 합산을 피한다. |
| 센서 공백과 미분류 수면 | 공백은 수면 및 각성 합계에서 제외한다. 미분류 수면은 잠든 기록으로 포함한다. |
| 늦은 기상·일광 절약 시간·자정 | Calendar 날짜를 사용한다. 취침과 준비가 다른 날이면 날짜를 각각 표시한다. |
| 내일 기상 목표와 이미 지난 준비 시각 | 예약이 필요한 다음 행동을 보여 주고 기한이 지나면 예약하지 않는다. |
| 샘플 부족·권한 거절·예약 실패 | 각 상태를 문구로 구분한다. 기반 목표와 읽기 전용 데이터는 이용할 수 있다. |
| 언어 및 큰 글씨 | 한국어를 포함한 카탈로그 문구를 유지하고 좁은 화면에서 값 및 선택기를 쌓는다. |

## Verification

- 계획 단계와 최종 diff에 `scripts/plan-ui-tests.py --base origin/main`를 실행하고 실제 소비자에 맞는 selector를 정한다.
- 신규 타임라인, 일정 및 알림 경계 unit selector와 기존 SleepStage 분류 소비자를 중심으로 실행한다.
- iPhone, iPad, Duo 접힘·펼침은 영향받는 경로와 캡처 상태를 전용 기기에서 확인한다. 진입점과 신규 화면은 Wellness H01 및 신규 수면 흐름 ID로 추적한다. watchOS UI에는 이번 변경의 직접 진입이 없다.
- build/unit/UI는 동시에 실행하지 않는다. 대상 실행기의 기본 jobs 2/index store off 및 build 900초, unit/UI 1,200초 예산을 적용한다. 동일 소스와 환경의 결과는 단계 사이에서 재사용한다.

## References

- [HealthKit sleep analysis categories](https://developer.apple.com/documentation/healthkit/hkcategoryvaluesleepanalysis)
- [HealthKit sample sources](https://developer.apple.com/documentation/healthkit/about-the-healthkit-framework)
- [User Notifications](https://developer.apple.com/documentation/usernotifications)
