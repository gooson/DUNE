---
tags: [today, calendar, swiftdata, healthkit, historical-snapshot]
category: architecture
date: 2026-12-05
severity: important
related_files:
  - DUNE/Data/Services/TodayHistory.swift
  - DUNE/Presentation/Dashboard/DashboardView.swift
  - DUNE/Presentation/Dashboard/ConditionScoreDetailViewModel.swift
related_solutions:
  - 2026-10-30-shared-score-history-contract.md
---

# Today에서 저장된 날짜 열기

## Problem

Today의 실시간 요약에는 최신 값으로 대체하는 지표가 있다. 같은 요약을 과거 날짜에 쓰면 그날 기록이 없는 상태와 다른 날의 측정이 섞인다. 컨디션 상세도 기본적으로 현재 시점의 차트 범위를 사용한다.

## Solution

Today가 달력상의 연·월·일을 소유한다. 달력은 한 달의 컨디션 시각, 수면 집계일, 운동 시작 시각을 읽는다. 사용자가 날짜를 확정하면 월 조회 결과를 넘겨 같은 데이터로 기록 표시와 상세 요약을 만든다. 자정 경계는 달력으로 얻은 하루의 시작 이상과 다음 날 시작 미만이다. 저장된 0점과 누락은 각각 값과 nil로 유지한다.

컨디션 상세의 과거 경로는 선택일을 끝으로 저장된 스냅샷만 읽는다. 같은 시각에 여러 스냅샷이 있으면 행의 갱신 순서를 사용한다. 화면에는 저장 형식의 시간 정밀도를 표시한다. 운동 행은 실제 시작 시각을 표시하고 기존 상세를 연다. 수면 합계는 기존 기상일 집계를 사용한다.

## Prevention

TodayHistoryTests는 23시간·25시간인 날짜, 다음 날 자정, 0점, 같은 시각의 중복과 운동 중복을 다룬다. TodayDateHistoryUITests는 합성 기록으로 달력의 표시, 상세 왕복, 오늘 복귀를 검사하도록 작성했다. 실제 캡처와 테스트 실행 결과는 해당 실행의 xcresult에서 확인한다.

## Lessons Learned

화면에서 같은 날짜를 표시하더라도 저장 시각, 수면 집계일, 운동 시작 시각의 의미는 다르다. 하나의 시간으로 바꾸면 원래 기록의 정밀도나 소속 날짜를 잃는다.
