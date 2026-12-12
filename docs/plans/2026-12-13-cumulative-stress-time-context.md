---
topic: cumulative-stress-time-context
date: 2026-12-13
status: implemented
confidence: high
related_solutions:
  - docs/solutions/architecture/2026-11-02-cumulative-stress-detail-redesign.md
  - docs/solutions/general/2026-11-21-reference-r09-stress-source-evidence.md
related_brainstorms:
  - docs/brainstorms/2026-03-29-today-tab-evolution.md
---

# 누적 스트레스 시간대와 운동 맥락

## Context

Today의 T05 누적 스트레스 상세에서 같은 날 기록된 점수와 운동을 함께 확인한다. 기준은 원격 main 5e957482be275f9150e8a5e3c6621b0f49464c1e다. 기존 Bevel 시안에서 6시간 보기, 한 시간 선택, 운동 겹침, 기록 근거와 돌아가기를 승인받았다.

## Requirements

- Today의 기존 카드에서 T05로 들어가 최근 30일 평가와 당일 시간별 저장 점수를 각자의 시간과 함께 읽는다.
- 포인터로 차트에서 시간대를 고르거나 접근 가능한 시간 선택으로 같은 동작을 실행한다. 선택값, 저장 공백, 운동의 겹친 부분, 최신 저장 구간을 구분한다.
- 점수와 운동의 공통 시간축이 유지된다. 운동은 HealthKit의 기록된 시작·종료 시각으로 표시하고 겹치는 시간만 강조한다.
- 기록 근거에서 앱의 저장 기록, 당시 계산에 쓰인 개별 입력을 확인할 수 없는 상태, 별도로 조회한 HRV 측정값·시각·가능한 출처를 표시한다.
- 로드 오류, 지원하지 않는 환경, 빈 조회, 점수 계산에 필요한 기록 부족을 구분한다. R09가 Today에서 설명하는 부족 상태를 활용한다.
- T05의 기존 장기 이력과 계산·저장 규칙은 유지한다. T05에 연결된 기록 근거는 Today 스택에 push한다.

## Approach

시간별 저장 기록을 읽는 기존 `ScoreRefreshService.fetchStressHistory`를 사용한다. `createdAt`은 공용 행 수정 시각이므로 평가 시각에 쓰지 않는다. HealthKit 운동 조회는 구간 겹침을 사용하고 선택 구간은 반개방 범위로 비교한다. HRV는 같은 날 조회 가능한 샘플을 시간으로 필터링하고, 개인 범위 화면의 원자료 타입과 출처 의미를 재사용한다. 시각과 운동을 기반으로 새 스트레스 모델을 도입하는 방법은 입력·검증·저장 계약이 별도이므로 이 작업 범위 밖이다.

- [Apple HealthKit 샘플 범위 옵션](https://developer.apple.com/documentation/healthkit/hkqueryoptions)
- [Apple Charts 좌표의 값 변환](https://developer.apple.com/documentation/charts/chartproxy/value(atx:as:))

## Affected Files

| 경로 | 변경 |
|---|---|
| `DUNE/Domain/Models/CumulativeStressDay.swift` | 시간 슬롯, 점수, 운동과의 겹침 |
| `DUNE/Data/HealthKit/{WorkoutQueryService,VitalSourceQueryService}.swift` | 운동 구간과 HRV 원자료를 하루 범위로 조회 |
| `DUNE/Presentation/Dashboard/CumulativeStressDetailView.swift`, `Components/CumulativeStressDay*.swift` | 시간별 차트와 접근 가능한 선택, 근거로 이동 |
| `Shared/Resources/Localizable.xcstrings` | 영어·한국어·일본어 문구 |
| `DUNETests/CumulativeStressDayTests.swift`, `DUNEUITests/Full/CumulativeStressDayUITests.swift` | 경계와 단계 검증, 실제 화면 캡처 |
| `docs/design/layout-map/`, `docs/design/phone-design-map/` | T05와 근거 화면 계약, 구성별 실제 화면·출처 |

## Steps

1. T05 레이아웃 계약에서 최근 30일과 시간대별 기록을 분리하고 근거 화면의 위치를 정한다.
2. 실 데이터 조회와 하루 모델을 연결한다. 입력별 비동기 성공/실패를 독립적으로 유지한다. 같은 운동이 자정을 가로지르거나 두 버킷에 걸치는 경우 시작과 종료를 잘라 그린다. 약간 불규칙한 현지 시간과 DST에서도 저장 모델과 같은 `Calendar`의 시(hour) 구간을 쓴다.
3. 차트와 텍스트 선택의 선택 상태를 하나로 연결하고 근거에서 돌아오면 값과 구간을 유지한다. 넓은 환경은 차트와 선택을 두 열로, 좁은 환경과 접근성 큰 글씨는 한 열로 표시한다. 색 외에도 공백과 선택을 구분한다.
4. 관련 검사와 한국어·영어·일본어 카탈로그를 확인한다. 새 기능 공지 대상으로 기록하고, 실제 캡처 및 진입 경로를 준비한다.

## Edge Cases and Risks

| 상태 | 처리 |
|---|---|
| 점수 없음 또는 값 0 | 기록 없음과 실제 0점을 분리하고 점수 공백에는 연결선을 그리지 않는다. |
| 오늘보다 뒤의 시간 | 평가 시점 이후의 슬롯에는 값을 배정하지 않는다. |
| 운동이 경계에 닿음 | 양의 길이로 겹칠 때만 해당 버킷에 포함한다. |
| 원자료를 읽을 수 없음 | 운동과 HRV의 실패를 각각 표시하고 읽은 점수도 남긴다. |
| 출처 또는 수신 시각 미기록 | 해당 필드를 확인할 수 없는 상태로 읽는다. |
| 동일 시각 HRV 샘플 | 같은 시간대 참고 샘플이며 점수 사용 근거로 채택하지 않는다. |
| 변경 영향 | iOS 앱 T05 경로와 해당 iPad·Duo 레이아웃. Watch, 위젯, SwiftData 모델은 변경 범위 밖이다. |

## Testing Strategy

- 단위 `DUNETests/CumulativeStressDayTests`에서 DST, 날짜 경계, 공백, 0과 잘못된 값, 운동 겹침, 원자료 조회 상태를 검증한다. 기존 `CumulativeStressDetailViewModelTests`는 기록 전달·요약 회귀와 함께 실행한다.
- 앱 UI `DUNEUITests/CumulativeStressDayUITests/testTimelineSelectionEvidenceAndReturn`과 변경이 인접한 기존 T05 핵심 selector를 전용 iPhone에서 실행한다. iPad 및 Duo 접힘·펼침에 같은 새 경로의 네이티브 화면을 확보한다. 집중 상태, 공백, 출처 확인 불가, 근거 왕복을 확인한다.
- `plan-ui-tests.py --base origin/main`을 계획·UI·해결 단계에 실행한다. 대상 지정 앱 테스트가 같은 구성을 컴파일한 증거를 빌드 게이트에 재사용한다. Work별 실행 하나, jobs 2, index OFF, 대상 실행 deadline 1,200초를 적용한다.
- 새 화면과 상태를 실제 캡처의 PNG·소스·selector로 연결하고, 갤러리 링크와 테마·글자 가독성을 검토한다.

## Confidence

높음. 기존 저장값으로 동작한다. HealthKit의 보이는 샘플만 표시하므로 읽기 제한이나 미수신에서 관찰 가능한 기록 범위가 달라진다.
