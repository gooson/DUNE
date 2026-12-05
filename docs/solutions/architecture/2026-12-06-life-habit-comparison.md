---
tags: [life, habits, sleep, swiftdata, calendar, dst]
category: architecture
date: 2026-12-06
severity: important
status: implemented
related_files:
  - DUNE/Domain/UseCases/HabitComparison.swift
  - DUNE/Data/Services/HabitComparisonRecords.swift
  - DUNE/Presentation/Life/HabitLogResolution.swift
related_solutions:
  - 2026-10-28-life-daily-totals-and-accessibility
  - 2026-11-06-life-habit-l08
---

# 전날 습관과 다음 날 측정을 연결할 때 기록의 의미를 보존하기

## Problem

습관의 일일 기록은 레거시 양수 기록, 교체 총합, 0 삭제 표식, 명시적인 ‘안 함’이 한 날짜에 모일 수 있다. 수면 기록에는 측정 종료 시각과 날짜 이력에서 쓰는 기상일이 각각 있다. 날짜나 0을 일괄 처리하면 비교군의 평균과 기록 상세가 어긋난다.

## Solution

- 빠른 기록에서 두 상태를 저장할 수 있는 수동 체크형 습관을 선택한다. 관계와 조회가 전달한 로그를 기존 resolver로 합치고, 양수 수동 기록과 명시적 ‘안 함’을 그룹에 넣는다.
- 최근 60개 기상·측정 날짜를 달력 일수로 계산한다. 각 측정 날짜에 전날의 습관 기록을 연결한다. 수면은 이미 배정된 기상일, 컨디션은 선택 날짜에 저장된 최신 유효 스냅샷을 사용한다.
- 기상일과 실제 시각을 모두 보존해 자정 전에 끝난 수면의 상세가 어느 측정인지 알 수 있게 한다. 날짜당 표본은 한 건이며 평균과 차이는 두 그룹이 각각 5일을 채우면 표시한다.
- 기존 Life의 기록 변경 및 공통 건강 데이터 갱신 신호로 결과를 다시 읽는다. 설정의 선택 목록은 기록이 바뀔 때만 다시 계산한다.

## Prevention

- 60일 시작·끝, DST 양방향, 기존 기상일·실제 시각 불일치, 명시적 안 함과 삭제 표식, 유효한 0점, 한쪽 표본 부족을 각각 검증한다.
- 비교 설정에서 두 그룹을 만들 수 있는 기록 유형을 선택한다. 빠른 기록의 저장 규칙이 달라질 때 비교 선택 조건을 함께 확인한다.
- 비교 결과에서 표본을 대조할 수 있도록 실행한 지표와 날짜 쌍의 실제 값을 상세에서 읽는다.

## Lessons Learned

측정값의 원시 시간과 보고서에서 사용하는 날짜를 함께 전달하면 분석 분모와 상세 화면의 출처를 같은 계약으로 유지할 수 있다.

## Validation

선택 단위 검사 36개와 전용 iPhone·iPad·Duo 접힘 및 펼침의 UI 검사 8개가 통과했다. 최신 main의 UI 계획 검증기로 실제 실행 결과를 확인했다. [실제 화면과 기기별 결과](../../design/phone-design-map/actual/habit-comparison-2026-12-06/index.html)
