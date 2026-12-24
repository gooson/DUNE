---
tags: [sleep, healthkit, wake-day, time-zone, vital-signs, swiftui, accessibility]
category: architecture
date: 2026-12-24
severity: important
related_files:
  - DUNE/Presentation/Sleep/NightSleepDetailView.swift
  - DUNE/Data/HealthKit/NightSleepInsightsQueryService.swift
  - DUNE/Data/HealthKit/SleepQueryService.swift
  - DUNE/Domain/Models/NightSleepInsights.swift
related_solutions:
  - docs/solutions/healthkit/2026-03-04-all-data-sleep-awake-alignment.md
---

# 지난밤 수면의 활력 징후와 수면 시간 추세

## 문제

지난밤 수면(H17)에서 단계별 기록과 별도로 수면 중 측정 지표의 평소 범위와 여러 날의 수면 시간을 확인할 수 없었다. 수면 기록을 함께 비교하려면 늦은 기상과 서머타임, 미측정 지표가 날짜나 평균을 왜곡하지 않도록 처리해야 했다.

## 해결

- `NightSleepInsightsQueryService`는 현재와 과거의 수면을 같은 기상 날짜 기준으로 읽는다. 수면은 현지 정오를 기준으로 귀속하고 늦게 이어진 구간을 앞 날짜에 유지한다. 단계 미분류 기록도 유효한 수면 시간으로 반영한다.
- 심박수는 실제 측정 시작 시각으로 수면 구간에 넣는다. 호흡수·손목 온도·혈중 산소는 측정 종료 시각을 사용한다. 이 차이 때문에 손목 온도는 수면 시작 전부터 측정된 표본도 조회 범위에 넣어야 한다.
- 지표마다 직전 27일 중 7일 이상의 유효한 관측값으로 평소 범위를 계산한다. 손목 온도는 과거 평균에서 얼마나 달라졌는지 표시한다. 유효한 수치와 기준이 부족한 경우는 구분한다.
- HealthKit을 직접 사용할 수 없는 기기는 Wellness가 받은 공유 수면 합계를 사용한다. 단계와 센서 값은 없는 상태로 표시하고, 전달받은 기록은 추세의 해당 날짜에 채운다.
- 28개의 날짜 칸을 유지하며 이전 23일과 최근 5일의 관측 평균과 기록 수를 보여 준다. 최근 구간에 표시 날짜를 포함하고, 기록이 없는 날짜는 빈 칸으로 둔다.
- 첫 조회에서는 수면 단계를 먼저 표시한다. 같은 날짜에서 새로 읽을 때는 이전 화면을 유지하다가 단계와 두 카드의 데이터를 함께 교체한다. 이렇게 날짜와 지표 선택도 유지한다.
- 선택한 수면 구간의 시각과 출처는 차트 아래에 표시한다. 단계별 합계와 각성 기록을 펼친 뒤 가장 오래 깬 시간을 누르면 선택한 구간으로 돌아간다. 행의 빈 영역도 누를 수 있게 터치 영역을 지정한다.

## 회귀 방지

- 기상 날짜 경계는 경과 시간에 12시간을 더하는 방식 대신 현지 시각을 기준으로 계산한다. 자정이 없는 날짜를 지나도 이후 날짜는 각 날짜의 시작으로 정규화한다.
- 날짜 차트의 하루 수면 시간과 같은 날 활력 징후의 수면 시간을 단계 화면의 합계와 비교한다. 범위 판정에는 원래 정밀도를 사용하며 표시하는 수치는 단위별로 반올림한다.
- XCUITest에서 실제 Wellness 진입을 사용한다. 기록 공백 날짜, 지표 미측정과 기준 계산 중, 범위 밖 측정, 최대 글자 크기, 앱 복귀와 가장 오래 깬 시간 행을 서로 다른 선택 검사로 유지한다. HealthKit 장비와 실제 건강 권한 조합은 별도 실기기 범위다.

사용자에게 보이는 두 카드 추가로 다음 새 소식 후보에 포함한다. 시작 경로는 Wellness → 최근 수면 → 지난밤 수면이다.

[H17 실제 앱 캡처와 검증 출처](../../design/phone-design-map/actual/night-sleep-insights-2026-12-24/index.html).
