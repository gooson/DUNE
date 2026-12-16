---
topic: Today 인사이트
tags: [today, insight, healthkit, swiftui]
date: 2026-12-16
category: plan
status: implemented
confidence: medium
related_solutions:
  - 2026-12-06-today-brief-selected-day-evidence
  - 2026-12-06-today-timeline
  - 2026-12-13-today-energy-timeline-inputs
related_brainstorms: []
---

# Today 인사이트 구현 계획

## 범위

승인된 [iPhone 시안](../design/layout-map/today-insight-prototype.html)과 [T03·T21·T22 배치 계약](../design/layout-map/today-insight-t03-t22.md)을 구현한다. T03의 기존 하루 브리핑 위치에서 확인된 수면, 당일 완료 운동, 저녁 활동을 보여준다. 과거 T21과 상세 T22는 선택일에 고정한다. 컨디션·에너지 잔량·운동 준비도, 예정 운동, 알림의 오늘 요약 및 기록 진입은 기존 경로를 사용한다.

## 조사 및 접근

기존 브리핑 계획은 2026-12-06 수면·T22·T23 도입 이력이다. 이번 계획은 시간대·운동 수신을 연결한다. `TodayBriefEvidence`와 `VitalSourceLoader`의 수면 채택 규칙을 재사용한다. 중복 운동 조회보다 TodayTimeline의 이미 채택한 날짜별 운동을 값 타입으로 스냅샷한다. Watch 종료 신호는 앱 내부의 검증된 `WatchWorkoutSnapshot` 터미널 이벤트만 사용한다. [HealthKit 샘플 시각](https://developer.apple.com/documentation/healthkit/hksample), [Apple 접근성 가이드](https://developer.apple.com/design/human-interface-guidelines/accessibility).

| 고려한 접근 | 판정 |
|---|---|
| 타임라인의 채택 운동을 같은 날짜 카드에 전달 | SwiftData·HealthKit 중복 제거, 삭제 기록 및 실패 상태를 재사용하므로 채택 |
| 별도 HealthKit 운동 로더 | 같은 운동 중복 채택과 두 로더의 실패 상태 불일치 가능성으로 제외 |
| 기존 하단 일일 요약 재사용 | 순위 선택을 위한 고정된 운동 증거와 수신 상태가 없으므로 하단 문장·알림은 유지하고 인사이트 입력으로 사용하지 않음 |

## 영향 파일

| 파일 | 작업 |
|---|---|
| `DUNE/Domain/Models/TodayInsight.swift` · `DUNETests/TodayInsightTests.swift` | 선택일, 종료 이후 60분, 17시, 미확인 상태 선택 및 집계 |
| `TodayTimelineView.swift` · `TodayTimelineSource.swift` · `DashboardView.swift` | 기존 타임라인의 채택 운동, 출처 가용성과 표시 시 전달 |
| `WatchSessionManager.swift` · `StepsQueryService.swift` | 실제 종료 신호, 선택일 당일 기준 시각의 걸음 집계 |
| `TodayDailyBriefView.swift` · `TodayInsightCard.swift` | 강조면, 비례 그래프, 안정적인 T22 값 전달, 기존 T23 유지, 다시 시도 |
| `Shared/Resources/Localizable.xcstrings` | 영·한·일 문자열 및 보간 타입 |
| `TodayBriefUITests.swift` · `TodayInsightUITests.swift` · Debug fixture | 같은 경로의 핵심 이동과 정상/지연/누락/실패 사례 및 캡처 |
| 레이아웃 맵 · 실제 화면 디자인맵 | 시안과 새 앱 캡처 출처 등록 |

## 구현 단계

1. 날짜와 순위 선택 통계를 순수하게 만들고 이전 14일 비교는 현재 모델을 사용한다. 자정은 로컬 일자 종료 경계로 쓰며 표시 시각과 기록 시각을 구분한다.
2. 일별 타임라인 채택 운동과 종료 신호를 스냅샷으로 읽는다. 신규 확인 중일 때 저장된 다른 운동을 그 종료 신호와 연결하지 않는다. 거리는 저장된 값에서만 표시한다. 로컬 기록에 종료 시각이 없고 종료를 산출할 수 없는 기록은 완료 시각을 표시하지 않는다. 걸음은 시각을 제한한 성공 조회만 적용한다.
3. 시안의 큰 값과 상태, 비례 그래프, 기존 탐색을 적용한다. T22는 열 당시 스냅샷을 받아 표시한다. 현재 조회 실패와 기록 없음, 접근 불가를 구분한다. 하단의 기존 요약과 알림은 장문의 해석 경로로 남긴다.
4. 영·한·일 카탈로그, 테스트와 범위에 맞는 기기 캡처를 확인한다. 앱 구현/시안 수치와 실제 검증 출처를 구분한다.

## 경계 및 리스크

- 과거일을 표시하는 동안 오늘 데이터가 비동기로 도착해도 활성 요청 키가 일치할 때만 채택한다. Watch 종료 시각은 기기에서 전달된 값이며, 완료 자료가 없는 경우 점수 변경이나 수신 시각을 만들어 내지 않는다.
- WorkoutSummary 원본 ID, DUNE 로컬과 연결된 HealthKit ID 및 운동 시작 시각을 기존 증거와 함께 사용한다. 저녁 운동은 기존 타임라인의 당일 귀속과 기준 이전에 확보한 기록으로 한정한다. 요약이 일부 출처에 한정되면 명시한다.
- 건강 데이터가 제한되거나 오지 않으면 확인된 값만 유지한다. 외부 앱 운동에는 DUNE이 실제 종료 신호를 받지 못할 수 있으므로 해당 HealthKit 운동을 채택한 시점부터 표시한다.
- 자료에는 분석 대상 건강 레코드의 로깅이나 신규 지속 저장을 추가하지 않는다. 출처/시간 정확성, 접근성 레이아웃, 렌더링 후 탐색을 리뷰한다.

## 검증 전략

- 단위: `TodayInsightTests`, `TodayBriefEvidenceTests`. 날짜 격리, 신호와 다른 운동의 구분, 저녁 합계 및 부분 조회, 60분/자정.
- UI: 기존 Today 브리핑의 근거·계획 진입 및 과거 복귀, 새 인사이트의 수신 전후·저녁·재시도. 새 캡처는 T03·T21·T22만 영향받는 iPhone/iPad/Duo 순서로 수집한다. 표준 UI 실행기 및 worktree 전용 기기를 사용한다. 로컬 전체 회귀는 실행하지 않는다.
- 카탈로그: 변경 전후와 빌드 이후 `swift scripts/format-xcstrings.swift --check --check-manual`.
- 실제 iPhone 시뮬레이터 확인 단계에서는 앱이 열린 합성 예시에서 요약을 살피고 근거로 이동한 뒤 같은 날짜로 돌아온다. 소유 기기의 PNG와 테스트 결과를 같이 확인한다.

## 출시 공지 후보

Today에서 오늘 인사이트를 찾는다. 아침에는 지난밤 수면, 운동 후에는 확인된 운동, 저녁에는 당일 활동을 살펴볼 수 있다. 측정 근거를 열면 어떤 기록과 기준 시각을 사용했는지 확인한다. [실제 앱 캡처](../design/phone-design-map/actual/today-insight-2026-12-16/index.html)
