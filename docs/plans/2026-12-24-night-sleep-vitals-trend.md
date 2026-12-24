---
topic: night-sleep-vitals-trend
date: 2026-12-24
status: implemented
confidence: high
---

# 지난밤 수면의 활력 징후와 수면 시간 추세

## 범위와 접근

Wellness → 최근 수면 → 지난밤 수면(H17)에서 승인된 Astra 시안대로 단계 시간축 아래에 활력 징후와 수면 시간 추세를 넣는다. 구간 선택 직후 시간과 출처를 표시한다. 단계 합계와 각성 기록은 두 카드 다음의 펼침 영역에 둔다. 오늘 밤 계획으로 이어지는 탐색을 유지한다.

- 기존 HealthKit 조회와 `NightSleepTimeline.primary`를 사용해 현재 및 이전 밤 구간을 정한다. 심박수·호흡수·손목 온도·혈중 산소·수면 시간의 평소 범위는 지표별 유효 과거 밤으로 계산한다.
- 최근 5일(표시일 포함)과 그 직전 23일의 관측 평균과 기록 수를 비교한다. 기록이 없는 날은 빈 열로 남긴다.
- 한 지표의 미측정이 다른 지표와 추세를 막지 않게 한다. 새 날짜의 화면에서 이전 조회 결과가 나오지 않게 한다.
- T06 야간 건강 시계열 대신 H17에서 요약을 바로 확인한다. 날짜·지표마다 반복 조회하는 방식 대신 기존 범위 조회를 활용한다.

## 영향 파일과 순서

1. `DUNE/Domain/Models/NightSleepInsights.swift`, `DUNE/Data/HealthKit/NightSleepInsightsQueryService.swift`와 단위 테스트에 날짜, 기준 범위, 누락을 구현한다.
2. `NightSleepDetailView.swift`, `Presentation/Sleep/Components`의 두 카드, `NightSleepFlowFixture.swift`와 문자열을 연결한다. 큰 글씨와 보이스오버를 지원한다.
3. `DUNEUITests/Smoke/NightSleepFlowUITests.swift`에서 Wellness 진입, 차트 선택, 데이터 누락, 구간·합계 탐색을 검사한다. H17 레이아웃 계약과 실제 화면 디자인맵을 갱신한다.

## 검증과 위험

- 단위 검증은 기간 경계, 달력/DST, 무효값, 현재 밤 제외, 기록 공백과 기준 부족을 다룬다.
- 화면의 기존 수면 합계와 당일 추세 값이 일치해야 한다. 합성 데이터로 정상·부분 누락·기록 부족을 검사한다.
- 전용 iPhone, iPad, Duo 접힘·펼침 시뮬레이터에서 H17의 실제 경로, 영향받는 컨트롤과 새 PNG를 검사한다. 실제 UI 조건을 충족한 뒤 일반 merge commit으로 통합한다.
- HealthKit 장비와 권한 조합 중 시뮬레이터에서 표현할 수 없는 경우는 별도 기록한다. 카드의 선택값은 화면 안에서 유지한다.

참고 [수면 시간 집계 일관성](../solutions/healthkit/2026-03-04-all-data-sleep-awake-alignment.md) · [활력 징후 차트의 상단 잘림](../solutions/general/2026-03-29-nocturnal-vitals-chart-top-clipping.md)
