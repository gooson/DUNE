---
topic: today-recovery-sleep
date: 2026-12-26
status: implemented
confidence: high
related_solutions: [docs/solutions/architecture/2026-12-13-nightly-sleep-timeline-and-reminder.md, docs/solutions/general/2026-10-25-today-reading-hierarchy.md]
related_brainstorms: [docs/brainstorms/2026-03-29-sleep-detail-ux-consistency.md]
---

# 오늘의 회복 & 수면

## Context

T03에서 지난 수면과 부채를 본 뒤 웰니스 H17로 이동해야 평소 범위와 수면 추세를 확인할 수 있다. [승인 시안](../design/layout-map/today-recovery-sleep-proposal.html)에 따라 카드 안에서 두 분석을 제공한다.

## Requirements

기존 수면 지표 헤더, 부채, 인사이트 닫기와 공유를 유지한다. 다섯 지표 선택과 28일 추세 날짜 선택, H17 진입을 추가한다. 큰 글씨와 좁은 폭에서 값과 상태를 읽을 수 있어야 한다.

## Approach

H17의 주 수면 구간과 개인별 범위 계산, 선택 UI를 공유한다. 카드에서 필요한 시점에만 조회해 대시보드 초기 로드를 지연시키지 않는다. 기존 7일 차트는 분석을 사용할 수 없는 경우에만 유지한다. 별도 쿼리 및 차트 구현은 날짜·선택 동작이 달라질 여지가 크다.

## Affected Files

| 범위 | 영향 파일 |
|---|---|
| 오늘 | DashboardView, DashboardViewModel, RecoverySleepCard |
| 지난밤 수면 | NightSleepDetailView, NightSleepVitalsCard, NightSleepTrendCard, NightSleepFlowFixture |
| 검증 | NightSleepInsightsTests, DashboardViewModelTests, NightSleepFlowUITests, TodayReadingUITests, DashboardSmokeTests |
| 문서 | T03 레이아웃, 실제 화면 맵, 기능 공지 초안 |

## Implementation Steps

1. 기존 수면 기록의 날짜, 권한, 미러링 여부를 확인하고 H17과 같은 합계·추세를 만든다. 합계와 날짜를 단위 테스트로 검증한다.
2. 두 분석을 작은 섹션으로 재사용하고 Today의 별도 H17 경로를 연결한다. 기존 헤더와 공유의 입력을 확인한다.
3. 합성 기록으로 지표와 날짜, 누락, 기준 부족, 뒤로 가기, 헤더와 공유를 검증한다. 기기별 캡처와 공지 초안을 등록한다.

## Edge Cases

과거 기록은 지난밤으로 표시하지 않는다. 미러 데이터는 허용된 합계만 사용한다. 측정 누락은 빈 막대나 미측정으로 표현한다. 새 날짜와 권한 변경은 기존 조회를 무효화한다.

## Testing Strategy

전용 iPhone에서 변경된 수면 모델·대시보드 단위 테스트와 T03·H17 선택 UI를 실행한다. 전용 iPad와 Duo 접힘·펼침에서 같은 카드의 조작과 표시를 확인한다. 실제 화면 증거는 새로운 PNG와 접근성 트리를 기준으로 한다.

## Risks

조회 지연과 중복은 날짜·갱신 단위의 취소 및 결과 재사용으로 완화한다. 날짜가 바뀌거나 권한을 잃으면 오래된 값이 섞이지 않게 한다. 좁은 폭에서 지표별 행으로 전환한다.

## Confidence Assessment

기존 분석·상세·테스트 경로를 공유할 수 있다. 기기별 표시와 갱신은 실행 결과로 판정한다.
