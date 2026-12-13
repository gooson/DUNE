---
tags: [today, energy, healthkit, timeline, swiftui]
category: architecture
date: 2026-12-13
severity: important
related_files:
  - DUNE/Presentation/Dashboard/TodayEnergyView.swift
  - DUNE/Presentation/Dashboard/TodayEnergyChart.swift
  - DUNE/Presentation/Dashboard/TodayEnergyWindow.swift
  - DUNE/Presentation/Dashboard/TodayTimelineSource.swift
  - DUNE/Data/HealthKit/WorkoutQueryService.swift
related_solutions:
  - docs/solutions/architecture/2026-12-06-today-timeline.md
  - docs/solutions/healthkit/2026-12-05-wellness-sleep-source-intervals.md
---

# Today 에너지 타임라인에 실제 기록만 연결하는 방법

## Problem

에너지 화면은 전날 밤부터 이어지지만 기존 Today 타임라인은 선택 날짜 자정부터 운동을 읽는다. 종료 시각이 살아 있지 않으면 표시 시작 전에 시작한 운동을 누락할 수 있다. 상세에서 SwiftData가 관찰하는 행을 내비게이션 목적지 안에서 계속 투영하면 SwiftUI 그래프 갱신과 화면 이동이 서로 기다리는 문제가 생길 수 있다.

## Solution

- Today와 에너지 화면이 같은 요청의 현재 날짜 수면·운동 조회를 공유한다. 에너지 상세에서만 전날 운동과 선택 범위 안의 HRV를 읽는다.
- 전날 운동은 로컬 날짜 시작부터 조회하고 실제 표시 창과 겹치는 경우만 남긴다. HealthKit 운동은 원본 종료 시각을 쓰고, 로컬 전용 운동은 유효한 기록 길이를 적용한다. 끝을 알 수 없으면 시작 점만 표시한다.
- 입력 상태 화면을 밀기 전에 기록을 한 번 계산해 전달한다. 소스 행의 내비게이션은 메인 액터에서 만들고 기존 Today 스택의 원본 화면을 사용한다.
- 초기 구현은 기록 타임라인을 제공했다. 운영 추정값의 구현은 [후속 해결책](2026-12-13-today-energy-model.md)을 따른다. 합성 배터리, 마지막 추정과 공백은 UI 테스트 인자를 갖춘 Debug 환경에서만 표시한다.

## Prevention

전날 늦게 시작해서 자정을 넘긴 수면, 표시 창 시작을 가로지르는 운동, 같은 기록의 반복 요청, 누락과 미추정, 상세에서 돌아올 때의 선택 구간을 각각 확인한다. 기록 읽기 실패와 수신값 없음은 다른 상태로 표시한다.

차트를 클리핑하면 맨 위 눈금과 양 끝 선이 잘릴 수 있다. 실제 캡처에서 축과 선을 확인한다. 상세 버튼을 탐색하는 UI 테스트는 화면 크기나 이전 스크롤 위치에 따라 버튼이 위쪽에도 있을 수 있으므로 양방향 탐색을 사용한다.

## Lessons Learned

집계된 일별 기록만으로는 구간을 복원할 수 없다. HealthKit 투영에는 실제 종료를 보존하고, 시작만 있는 기록의 표시를 집계와 구분한다. 화면 전환 검증에는 상세에서 원본까지 들어갔다가 돌아오면서 선택 구간을 재확인하는 동작이 필요하다.
