---
tags: [activity, workout-history, swiftui, healthkit, share-image]
category: architecture
date: 2026-12-24
severity: important
related_files: [DUNE/Presentation/Exercise/ExerciseSessionDetailView.swift, DUNE/Presentation/Exercise/HealthKitWorkoutDetailView.swift, DUNE/Presentation/Exercise/WorkoutPeriodHistoryCard.swift, DUNEUITests/Visual/PeriodHistoryShareUITests.swift]
related_solutions: [2026-12-24-period-history-sharing]
---

# Activity 운동 상세의 기간별 기록 복구

## 문제

Activity의 최근 운동과 전체 운동 목록은 개별 세션 화면인 W27·W28로 이동한다. PR #1256은 기존 기간 선택형 상세의 공유를 추가했으나 이 두 실제 진입점에는 기간 기록을 연결하지 못했다.

## 해결

- DUNE 운동 기록과 Apple Health 운동 기록 상세의 세션 헤더 직후에 동일한 기간 기록 카드를 표시한다.
- 운동 종류나 개별 종목 식별자로 기록을 조회한다. 캘린더 기준 일·주·월·6개월·년과 이전/다음 기간을 제공하며, 선택 세션의 날짜부터 탐색한다.
- 수동 기록과 HealthKit 기록의 정확한 링크 및 보존 원본 식별자를 중복 집계하지 않는다. 기록 ID와 HealthKit ID의 삭제 표식도 적용한다. 아직 기록되지 않은 값은 제외하고 불완전한 비교 구간은 변화율을 생략한다.
- 원래 기록의 세션 상세와 전체 세션 보기 경로를 유지한다. 공용 기록 공유 렌더러에서 A(기록 전체)를 기본값으로 하고 B(그래프 중심)를 선택할 수 있다.

## 검증

최종 검토 후 `PeriodShareTests` 14개 통과. iPhone 18 Pro (iOS 27.3)의 Activity → 전체 운동 → 선택한 운동, Activity → 최근 운동 → 수동 기록, Activity → 최근 운동 → Apple Health 기록에서 각각 실제 일·주·월 선택 및 A 기본 선택, B 전환, 미리보기 닫기와 선택 기간 유지 검사가 통과했다. 전체 운동 경로는 6개월·년, 이전/다음 기간과 지표 변경도 검증했다. 두 선행 UI 결과는 해당 소스 리비전을 유지하며, 삭제·중복·정확한 HealthKit 링크 관련 최종 리뷰 수정 후 단위 검사 및 Apple Health 직접 진입을 다시 실행했다. 초기 UI의 행 탐색 실패와 저장소 잠금 대기 실패를 구분해 보존했다. iPad·Duo 및 실제 기기는 이번 후속 검사에서 확인하지 않았다.

[실제 화면 15장과 접근성 출처](../../design/phone-design-map/actual/workout-period-history-restored-2026-12-24/index.html) · [검증 기록](../../design/phone-design-map/actual/workout-period-history-restored-2026-12-24/verification.json).
