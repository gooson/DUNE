---
tags: [today, workout-plan, readiness, healthkit, date-scope, swiftui]
date: 2026-12-06
category: architecture
status: implemented
severity: important
related_solutions:
  - 2026-12-05-workout-calendar
related_files:
  - DUNE/Domain/Models/TodayBriefEvidence.swift
  - DUNE/Presentation/Dashboard/Components/TodayDailyBriefView.swift
  - DUNE/Presentation/Dashboard/TodayHistoryView.swift
---

# Today 브리핑의 측정값과 운동 계획에 같은 날짜 적용

## 문제

Today의 날짜 선택은 과거 컨디션과 운동 기록을 찾아준다. 브리핑, 예정 운동, 준비도를 각각 오늘 기준으로 열면 과거 날짜에 오늘의 상태가 섞이고 원래 날짜를 다시 선택해야 한다.

## 해결

Today 날짜 탐색의 날짜를 브리핑과 두 상세 화면에 전달한다. 바이탈 소스 조회의 일별 채택 규칙을 사용하고 과거일은 다음 자정 전까지 조회한다. 수면 비교는 선택일 이전 14일에서 실제 기록이 있는 밤을 한 번씩 평균한다. 조회 실패와 미수신을 구분하고, 근거 화면의 출처 행은 그때 채택한 기록을 전달한다.

예정 운동은 훈련 캘린더의 선택일 저장 계획과 처방 행을 읽는다. 준비도는 같은 날짜의 유효한 저장 스냅샷에서 점수와 기준 시간을 가져온다. 이렇게 하면 과거일에 상태를 다시 계산하거나 다른 날짜의 준비도를 끌어오지 않아도 된다. 두 화면은 현재 Today 스택에서 열리고 날짜 선택은 루트가 유지한다.

측정 다시 읽기는 앱 갱신 코디네이터와 수동 새로고침에서 시작한다. 저장 템플릿은 계획에 템플릿이 있는 경우에만 해당 ID의 처방을 읽는다.

## 재발 방지

단위 테스트로 이전 14일 경계, 동일 날짜 표본 중복, HRV 미수신, 다음 날 자정, 저장 준비도 0과 무효 점수를 검사한다. UI에서는 상세를 실제로 열어 오늘 76점과 과거 41점, 서로 다른 루틴, HRV 일부 누락, 계획 없음, 측정 출처와 저장 템플릿의 이름·처방을 확인한다. SwiftUI LabeledContent가 제목과 값을 한 접근성 항목으로 노출하면 그 항목에서 값을 검증한다.

## 교훈

같은 날짜에 수면 요약과 측정 출처를 함께 표시할 때는 채택된 측정값을 한 차례 보여준다. 출처 조회가 되지 않아 저장된 수면 합계를 표시할 때는 출처 상태도 함께 설명한다. Duo의 화면 캡처 대상은 고정 해상도가 아니라 실행 직전 활성 패널의 해상도로 정한다.
