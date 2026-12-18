---
topic: health-trend-alerts
date: 2026-12-18
status: implemented
confidence: high
related_solutions:
  - ../solutions/architecture/2026-12-16-nightly-hrv-partial-sync.md
  - ../solutions/architecture/2026-11-02-metric-detail-visible-history-and-survey-reference.md
  - ../solutions/architecture/2026-03-04-notification-push-dedup-budget.md
---

# 건강 지표의 추세 변화와 알림

## Context

[승인한 Astra 시안](../design/layout-map/health-trend-alerts-proposal.html)을 실제 앱에 적용한다. 현재 지표 상세의 회귀선·기록 기간·평균 요약, Today와 Wellness 지표, 건강 알림함과 알림 설정을 활용한다. 기존 야간 HRV 이상 및 수면 부족 알림의 분할 수신과 중복 방지 계약을 존중한다. 기준 커밋은 원격 main `bb6922667471e1447cd68232f9cbc8a8adfd219f`이다.

## Requirements

- 다섯 지표에서 기록 상세의 월간 두 구간 평균선, 구간별 날짜·기록 수·평균·변화량과 근거를 표시한다. 기존 기간 선택 및 회귀선과 상세 진입을 사용할 수 있게 한다.
- Today와 Wellness에서 충분한 변화를 요약하고 해당 지표 상세로 연결한다. 부족·누락은 가짜 값이나 안정 상태로 표시하지 않는다.
- 이전 26일 중 14일 이상 유효한 기록, 최근 5일 모두 유효한 완료일을 요구한다. 최근 값이 각각 이전 평균의 같은 쪽에 있고 평균 차이가 임계값 이상일 때만 변화를 감지한다. 수면 30분, HRV 5 ms, 안정시 심박 3 bpm, 걸음 1,000, 체중 0.5 kg은 승인 시안의 제품 규칙이다.
- 당일 진행 중 합계를 제외한다. 날짜는 시간대·DST를 고려한 달력 일자이고 실제 0걸음과 누락을 구별한다. 유효하지 않거나 상충하는 일별 중복 집계는 제외한다. 수면의 wake-date 집계 및 기존 건강 지표의 단위를 따른다.
- 건강 데이터 업데이트와 앱 시작·복귀에서 재평가한다. 이미 발송한 같은 에피소드가 유지되는 동안 중복 발송하지 않는다. 늦게 도착한 기록과 누락은 재평가 가능해야 한다. 기준선 이동으로 회복을 오인하지 않고 회복 또는 반전 뒤 새 변화가 생기면 다시 알릴 수 있도록 한다.
- 추세 변화 알림 전체·지표별 설정, 잠금 화면의 수치 표시를 제공한다. 전체 기본 OFF, 지표는 전체 설정을 켜면 기본 ON, 잠금 수치 기본 OFF. OS 권한과 앱 알림함의 저장을 구분하고 기존 수신 기록을 설정 변경으로 삭제하지 않는다.
- 알림 탭 시 지표 및 당시 비교 기간에 연결한다. 기존 건강 알림과 하루·중복 제한을 고려한다. 다섯 지표가 하나의 타입 제한에 막히지 않게 한다.

## Approach

일별 집계 → 순수 `EvaluateHealthTrendUseCase` → UI와 알림이 동일한 비교 계약을 사용한다. 순수 에피소드 상태 전이는 완료된 날과 발송된 에피소드 기준선을 사용한다. 원자적 영속 상태에서 중복 평가를 거르고 기존 알림 서비스·인박스·경로와 연결한다. 상세의 차트 데이터 수명주기와 공유 모듈을 유지하고 신규 비교는 월 구간에만 적용한다. 월간 차트의 가시 구간과 비교 근거를 동기화한다.

| 대안 | 결정 |
|---|---|
| 단일 선형 회귀만으로 변화 감지 | 기존 표시 옵션으로 보존. 새 비교는 구간 평균과 5일 지속 여부를 사용. |
| 당일 평가 완료 플래그 | 일부 동기화에서 오탐·누락 가능. 재평가 허용, 발송 에피소드만 원자적으로 기록. |
| 전 지표 공용 타입의 일일 슬롯 | 지표별 상태와 중복 확인을 사용. |

## Affected files

| 영역 | 주요 파일 |
|---|---|
| Domain | `HealthTrend.swift`, `EvaluateHealthTrendUseCase.swift`, `EvaluateHealthTrendAlertUseCase.swift`, `HealthInsight.swift`, `NotificationInboxItem.swift` |
| Data | `HealthTrendQueryService`, episode/settings store, `BackgroundNotificationEvaluator`, `HealthKitObserverManager`, `NotificationThrottleStore`, `NotificationServiceImpl`, `NotificationInboxManager`, `StepsQueryService` |
| UI | `MetricDetailView`, `MetricDetailViewModel`, 공유 차트, `DashboardViewModel`/Today cards, `WellnessViewModel`/Wellness cards, notification settings, inbox, app notification routing |
| Resources | Shared string catalog en/ko/ja, 레이아웃 및 실제 디자인맵, 새 기능 공지 대상 기록 |
| Tests | `HealthTrendTests`, notification resolver/store/routing 및 기존 변경 소비자 tests, `HealthTrendUITests` |

## Implementation steps

1. 공통 비교·에피소드 모델, 단위·달력·기간·임계값·유효성 테스트를 구현한다.
2. 실제 HealthKit 집계와 observer/foreground 재평가, 영속 판단, OS/인박스 전달·라우트, 설정을 연결한다. 반복·회복·반전·늦은 동기화·권한 테스트를 작성한다.
3. 승인 시안의 차트 오버레이와 평균 카드, 요약 진입점·설정·기간 라우팅을 추가한다. 기존 지표와 차트 selection/navigation을 유지한다.
4. 영어·한국어·일본어 문자열을 등록하고 포맷/수동 추출 상태 검증, 앱의 변경 상태를 실제 캡처하여 레이아웃 맵과 동기화한다.

## Edge cases and risks

| 조건 | 처리 |
|---|---|
| 일부 또는 0일, invalid sample, 누락, 중복 날짜, DST | 날짜별 유효 관측을 유지하며 비교 대기. 실제 0걸음은 기록으로 인정. |
| 값·기간 변경, 과거 스크롤 | 기존 viewport source coverage 계약과 동일한 accepted source/날짜로 다시 비교. |
| 5일 평균 임계값 바로 아래/이상, 반대 날 하나 | 비교 결과와 알림 여부 분리. 양쪽 경계와 방향 전환을 검증. |
| 재실행·늦은 콜백·재수신·rolling baseline | metric episode claim 원자적, 완료 데이터에 재평가 가능. 회복 두 완료일 및 반전 기준 테스트. |
| 권한 미허용·개인정보 숨김 | 앱 알림함에 저장, OS는 권한 있는 경우에만 발송하고 수치 표시 opt-in을 지킨다. |
| 기존 notification route/앱 버전 | 기존 route와 타입 호환, 신규 경로의 날짜·지표 serialization 검증. |

## Testing strategy

- iOS unit: 비교/에피소드, query mapping 및 settings/notification persistence·resolver·route, MetricDetail과 변경 소비자 클래스의 정확한 selector. `scripts/test-unit.sh --ios-only --only-testing ...` 실행은 1200초 예산, 앱 target 컴파일 증거 재사용.
- iOS UI: 전용 worktree 시뮬레이터의 `HealthTrendUITests` selectors로 구간 평균/회귀선/누락/알림 설정과 라우트의 핵심 동작을 확인. `scripts/test-ui.sh`의 1200초 소유 프로세스 제한. 영향 기기 iPhone/iPad/Duo 접힘·펼침의 변경 화면 캡처. 기기·상태별 실제 실행 결과는 최종 증거에 기록.
- String catalog formatter 및 manual extraction 검사 전후. 코드 리뷰와 전문 관점 실행 후 수정 범위만 재검증한다. 전체 로컬 회귀는 요청되지 않았으므로 변경 경로 중심으로 선정하고 CI는 기존 정책을 따른다.
- 품질 및 출시: 검증 완료한 PR head를 정상 머지하고 첨부·정리 상태를 확인한다. 실제 UI 게이트나 원격 사전조건이 실패하면 머지하지 않는다.

## Confidence

High. 기존 데이터 쿼리와 차트·알림 패턴을 재사용했다. 실제 집계의 경계, 동기화 타이밍, 권한·에피소드 원자성과 기기별 UI의 선택 검증이 통과했다.

## Verification results

- 지정 iOS 단위 테스트 14개 스위트 193개 통과. 비교 기준 5종, 경계, 회복·반전, 늦은 데이터와 동시 호출, 권한·프라이버시, 알림함·라우트, 차트 완료일 필터, Today·Wellness 모델을 포함한다.
- 전용 iPhone 8, iPad 6, Duo 접힘 5, 펼침 5의 총 24개 기기별 선택 UI 흐름 통과. 최종 비교 차트 수정 뒤 iPhone 6, iPad 4의 선택 흐름을 다시 통과했다. Today·Wellness 화면의 기존 통과 캡처는 소스 커밋을 그대로 기록했다.
- iPad 최초 실행은 UI runner 6/6 통과와 별개로 갤러리 문서 수정 때문에 pipeline wrapper의 fingerprint가 무효화됐다. 이후 변경 차트와 설정의 지정 4개 재실행은 wrapper도 통과했다.
- [실제 캡처 37장](../design/phone-design-map/actual/health-trend-alerts-2026-12-18/index.html), [캡처 manifest](../design/phone-design-map/actual/health-trend-alerts-2026-12-18/manifest.json). Duo의 활성 디스플레이와 실제 PNG에 근거했다. 알림 응답은 합성 시스템 payload와 앱 알림함으로 검증했다. 실물 기기의 HealthKit·OS 전달은 이번 검증 범위에 포함되지 않는다.
- DUNE iOS 시뮬레이터 빌드 및 내장 Watch 앱 컴파일, DUNEVision 장치 타깃 빌드 통과. Vision에 기존 공용 타입 및 운동 중복 확장 소스의 타깃 등록 누락을 보완했다. 실제 Watch·VR 화면은 변경 대상이 아니다.
- 포맷·manual string extraction 및 테마맵 동기화 검사 통과. 전체 화면 인벤토리 감사의 15개 기존 미매핑 항목은 동일 원격 기준에서도 재현됐다. 이번에 추가한 SettingsDetailView(S11)는 등록해 신규 누락을 해소했다.
- 직접 5관점 및 전문 app-quality-gate·swift-ui-expert·apple-ux-expert 리뷰를 수행했다. P1 0, P2 15, P3 3 모두 해결. 대량 데이터 경로가 없어 perf-optimizer를, 에이전트 파일 변경이 없어 Agent-Native를 생략했다.

[해결책 기록](../solutions/architecture/2026-12-18-health-trend-alerts.md)

- 원격 iOS 검사 복구는 Xcode 27.2와 iOS 27.2의 런타임 결합, generic 컴파일 후 전용 simulator 부팅・목적지 readback・전체 테스트 실행 경로에 적용했다. 원격 main의 PR #1187을 통합해 새 소식 S10과 건강 알림 S11이 각각 고유하게 등록되도록 했다.
