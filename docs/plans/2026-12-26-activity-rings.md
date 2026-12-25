---
tags: [activity, healthkit, badges, themes]
date: 2026-12-26
category: plan
status: implemented
---

# 활동 링 기록과 배지 6종

## Context

승인된 [A01 시안](../theme-map/themes/activity-rings.html)은 성취 기록 다음에 오늘과 최근 7일을 표시한다. 월별 달력과 배지 상세는 서로의 날짜로 이동한다. [도감 복원 원칙](../solutions/architecture/2026-12-22-badge-universe-record-recovery.md)을 적용한다.

## Requirements

일별 활동 요약의 움직이기, 운동, 일어서기 목표와 실적을 보여준다. 움직이기 시간 모드, 목표 변경, 일시 정지, 부분 기록, 빈 날짜를 지원한다. 첫 햇살·일곱 빛·황금 사구·달의 길·별의 바다는 누적 1·7·20·30·50일, 긴 낮은 연속 7일이다. 앱의 12개 테마와 두 밝기를 사용한다. 새 기능 공지 대상이며 실제 화면과 사용 경로를 확보한다.

## Approach

HealthKit의 읽기 전용 활동 요약을 달력 날짜별로 정규화한다. 전체 조회로 획득일을 복원하며 당일 목표를 사용한다. 공유 도감은 누적과 연속을 별도 증거로 평가하고 한 묶음으로 표시한다. 개인 기록은 기존 로컬 도감에 보호된 획득 증거만 저장한다.

### Alternative Approaches Considered

운동 세션 집계로는 일어서기와 과거 목표를 복원하기 어렵다. 독립 배지 저장소는 도감·공유·복원 경로를 중복시키므로 기존 평가기와 저장소를 사용한다.

## Affected Files

| 영역 | 파일 |
|---|---|
| 원천과 판정 | HealthKitManager, ActivityRingHistory, 활동 요약 조회, BadgeUniverseCatalog |
| 배지 | BadgeUniverseModel, BadgeUniverseStore, BadgeUniverseViews, 배지 원화 |
| 화면 | ActivityView, ActivityDetailDestination, 활동 링 카드·달력·배지, 테마별 다이얼 |
| 검증 | ActivityRingTests, BadgeUniverseEvaluatorTests, ActivityRingUITests, 한국어·영어·일본어 카탈로그 |
| 문서 | 레이아웃·테마·실제 화면 맵, 공지 초안, 해결 기록 |

## Implementation Steps

1. 일별 기록과 도감 증거를 만들고 목표 변경, 누락, 중복과 연속일 단절을 단위 검증한다.
2. 승인된 시안에서 테마별 그림과 배지 원화를 추출하고 SwiftUI에서 실제 진행량과 선택 상태를 표시한다.
3. 활동 탭과 기존 도감 경로를 연결하고 연계 화면의 날짜·획득일·미획득 진행도를 검증한다.
4. 전용 시뮬레이터에서 경로별 상호작용과 실제 캡처를 확인하고 문서화한다.

## Edge Cases

유효하지 않은 값이나 목표, 누락·정지·미래 날짜는 달성에 포함하지 않는다. 날짜 연산은 달력 기준으로 수행한다. 빈 조회는 권한 거부로 단정하지 않는다. 기존 획득일은 유지하며 더 이른 실제 증거가 있을 때만 갱신한다.

## Testing Strategy

대상 단위 테스트에서 6개 경계, 현지 날짜·서머타임, 집계와 저장 복원을 확인한다. 표준 빌드 후 전용 iPhone·iPad·Duo에서 선택 가능한 UI 테스트를 실행한다. 기록 없음, 일부 기록, 달성, 필터, 획득일 이동, 테마와 큰 글씨를 실제 화면으로 확인한다.

## Risks

사용자 권한과 실제 Watch 동기화는 시뮬레이터 예시 데이터와 구분한다. 긴 이력은 단일 조회와 선형 집계로 처리하고 날짜 선택 시 재조회하지 않는다. 실제 화면 검증을 통과한 범위만 출시한다.

## Confidence Assessment

앱의 도감과 테마 인프라를 재사용했다. [실제 화면과 테스트 결과](../solutions/architecture/2026-12-26-activity-ring-history.md)에 시뮬레이터 검증 범위를 명시했다.
