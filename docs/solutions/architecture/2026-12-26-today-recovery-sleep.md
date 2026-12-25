---
tags: [sleep, healthkit, dashboard, wake-day, mirrored-data, swiftui, xctest]
category: architecture
date: 2026-12-26
severity: important
related_files:
  - DUNE/Presentation/Dashboard/Components/RecoverySleepCard.swift
  - DUNE/Presentation/Dashboard/DashboardViewModel.swift
  - DUNE/Presentation/Sleep/NightSleepDetailView.swift
  - DUNE/Presentation/Sleep/NightlyBedtimePlanView.swift
  - DUNEUITests/Smoke/NightSleepFlowUITests.swift
related_solutions:
  - docs/solutions/architecture/2026-12-24-night-sleep-insights.md
---

# 오늘 카드와 지난밤 수면 상세에서 같은 기록 읽기

## 문제

오늘 카드의 7일 그래프는 수면 부채 계산에 쓰인 표본을 표시했다. 웰니스 상세는 주 수면 구간과 그 구간에서 측정한 지표를 사용했다. 두 기준을 섞으면 낮잠이 있는 날에 카드 합계, 공유 이미지, 활력 징후의 수면 시간과 추세 마지막 값이 달라질 수 있다.

## 해결

대시보드가 읽은 기상 날짜의 단계에서 주 수면을 선택한다. 기록 날짜가 오늘과 다르면 기존 날짜와 주간 기록을 표시한다. 오늘 기록이 있으면 카드, 공유, 코칭과 브리핑에서 주 수면 시간을 사용한다. 일일 진행도에는 일일 합계를 유지한다.

카드가 보일 때 H17의 조회 서비스와 지표·추세 뷰를 사용한다. 같은 스냅샷을 다시 쓰는 동안 완료된 분석을 재사용하고, 이전 요청이 취소되면 집계와 화면 반영을 중단한다. 공유 데이터는 날짜별 합계만 사용한다. 취침 계획은 수면 부채를 계산할 수 없는 경우에도 최근 수면 기록에서 평균을 읽는다.

## 회귀 방지

- 낮잠이 있는 날, 지난 기록으로 대체된 날, 공유 합계와 누락일을 단위 테스트로 확인한다.
- 오늘에서 지표를 선택하고 공백 날짜로 드래그한 다음 상세에 들어가 합계를 비교한다. 카드 제목과 지난밤 수면 행의 목적지를 각각 검증한다.
- 22시부터 밤 시간대 인사이트가 표시된다. UI 초기화에서 당일 닫기 기록을 지우고, 초기화 없이 다시 열 때는 닫힌 상태를 확인한다.
- Duo는 테스트 전후 활성 패널과 실제 캡처의 해상도를 대조한다. 비활성 패널을 포함하는 XCTest 캡처 대신 전용 시각 검증 실행기를 사용한다.

## 교훈

수면 부채의 최소 기록 조건과 개인별 범위의 최소 기록 조건은 서로 다르다. 취침 계획과 그래프에서 필요한 관측일은 원본 합계에서 얻어야 한다. 같은 카드에서 선택값을 읽을 때는 화면에 표시되는 문구와 접근성 레이블을 모두 확인한다.

[기기별 실제 화면과 합성 기록 출처](../../design/phone-design-map/actual/today-recovery-sleep-2026-12-26/index.html)
