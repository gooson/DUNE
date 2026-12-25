---
topic: 측정값 강조와 기록 비교
date: 2026-12-25
status: implemented
confidence: high
related_solutions: [2026-11-02-stored-notification-message-reading-layout, 2026-12-21-inbody-source-aware-metric-history]
related_brainstorms: [2026-03-28-personal-record-overhaul]
---

# 측정값 강조와 기록 비교

## Context

체성분 알림의 BMI, 체지방률, 체중이 두 열로 나뉘어 마지막 칸이 비고 체중 변화량이 줄바꿈된다. 같은 문제가 운동 통계, 기간 합계, 신체 기록, 개인 기록에서 나타난다. 기존 T12 계획은 원문 보존과 680pt 읽기 폭을 정의한다.

## Requirements

- 저장된 값, 단위, 부호, 정밀도, 날짜, 출처와 상세 진입을 보존한다. 숫자에 임의의 기준·목표·추세를 붙이지 않는다.
- 일반 본문은 그대로 선택할 수 있다. 긴 값과 접근성 글씨는 여러 줄로 읽을 수 있게 한다.
- 기존 기능의 시각 개선으로 새 기능 공지 대상에서 제외한다.

## Approach

체중·평균 심박수·총시간을 강조하고 비교할 지표는 일관된 행으로 정렬한다. 신체 기록과 개인 기록은 서로 다른 단위와 출처를 비교할 수 있도록 목록으로 표시한다. 선택한 테마의 색상과 기존 원화를 활용한다. 각 화면의 본래 동작과 데이터 형식을 유지한다.

| 대안 | 장점 | 제약 | 결정 |
|---|---|---|---|
| 홀수인 마지막 카드 확장 | 최소 변경 | 수치와 변화량의 관계가 약함 | 기간 합계 보조 항목에 활용 |
| 대표 값과 비교 목록 | 값과 단위 관계가 분명함 | 항목별 우선순위 필요 | 화면별 적용 |
| 모든 화면에 같은 대표 값 | 통일성 | 서로 다른 기록의 상대적 중요도를 임의로 정함 | 비교 화면에는 목록 사용 |

## Affected Files

| 파일 | 변경 |
|---|---|
| Dashboard/NotificationHubView.swift, NotificationMessageContent.swift | 저장된 체중·변화량과 나머지 수치 |
| Exercise/HealthKitWorkoutDetailView.swift | 운동 통계, 누락 상태 |
| Shared/Detail/ExerciseTotalsView.swift | 기간 합계 |
| Wellness/BodyHistoryDetailView.swift | 지표별 변화, 최신 값과 출처 |
| Activity/Components/PersonalRecordsSection.swift | 개인 기록과 상세 링크 |
| DUNETests, DUNEUITests, 필요 시 UI fixture | 원문과 실제 진입 검증 |
| docs/design/layout-map, phone-design-map | 배치, 실제 캡처와 범위 |

## Implementation Steps

1. T12·W28·H06·A01·운동량 상세 배치 계약을 갱신한 뒤 저장된 측정값 표현을 분리한다. 단위 테스트로 형식과 순서를 확인한다.
2. 운동 통계와 기간 합계에 대표 값, 보조 행과 누락 상태를 적용한다. 기존 선택기와 상세 진입을 확인한다.
3. 지표별 기록과 개인 기록에 정렬된 값, 상세 이동, 출처, 추세, 개선량을 유지한다.
4. 전용 시뮬레이터에서 대표 상태와 접근성 글씨를 검증하고 실제 캡처를 등록한다.

## Edge Cases

| 조건 | 처리 |
|---|---|
| 1~3개 측정, 중복 이름, 혼합 본문 | 원본 인덱스 유지, 해석 불가 시 원문 |
| 체중 없음, 변화량 없음 | 있는 값만 표시 |
| 선택적 운동 값, 거리·칼로리 누락 | 기존 누락 표시와 조건 유지 |
| 첫 측정, 출처 혼합, 기록 없음 | 각 항목의 실제 출처·날짜와 상태 사용 |
| 좁은 화면, 큰 글씨, 긴 이름 | 수직 배치와 줄바꿈 |

## Testing Strategy

- 표준 빌드와 NotificationMessageContentTests, 관련 지표·기록 테스트를 선택 실행한다.
- UI는 T12 알림함 진입, W28 운동 통계, 운동 지표 기간 합계, H06 지표별 변화와 상세, A01 개인 기록과 상세의 실제 경로를 확인한다. 기본·누락·접근성 상태와 기기별 캡처를 구분한다.
- 전용 시뮬레이터와 단일 실행 잠금, 실행별 종료 제한, 원인 수정 후 실패한 항목만 한 번 재시도를 적용한다. 변경된 화면은 iPhone·iPad·Duo 접힘/펼침의 영향 상태를 확인한다.

## Risks

| 위험 | 빈도 | 영향 | 완화 |
|---|---|---|---|
| 과거 저장 형식의 손실 | 중 | 높음 | 원문 보존과 형식별 테스트 |
| 긴 숫자 겹침 | 중 | 높음 | ViewThatFits와 큰 글씨 검증 |
| 상세 버튼 누락 | 중 | 높음 | 화면 진입과 실제 링크 확인 |

## Confidence Assessment

기존 데이터와 화면을 재사용한다. 시뮬레이터에서 실제 글자 크기와 상세 이동을 확인해야 한다.


## 검증 결과

Today의 달리기 행 가운데를 눌렀을 때 화면이 이동하지 않아 버튼 라벨 전체에 터치 영역을 지정했다. iPhone·iPad·Duo 접힘과 펼침에서 같은 5.0km 기록의 상세 진입과 합계를 검증했다. [실제 화면과 출처](../design/phone-design-map/actual/metric-focus-2026-12-25/index.html)에 기기별 검증 범위를 기록했다.
