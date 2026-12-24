---
tags: [activity, workout-history, distance, strength, training-volume]
category: architecture
date: 2026-12-24
severity: minor
related_files: [DUNE/Presentation/Exercise/WorkoutPeriodHistoryCard.swift, DUNE/Presentation/Exercise/ExerciseSessionDetailView.swift, DUNE/Presentation/Exercise/HealthKitWorkoutDetailView.swift]
related_solutions: [2026-12-24-activity-workout-period-history]
---

# 운동 상세의 기본 기록 지표

## 문제

기간 기록 카드가 소요 시간을 먼저 표시해 달리기 거리를 보려면 매번 지표를 바꿔야 했다. Activity 목록과 세션 이력은 수동 운동 상세에 전달하는 종목 정보가 달라, 최초 선택에 호출부의 활동 유형만 사용하면 같은 근력 기록도 진입 경로에 따라 다른 지표로 열릴 수 있었다.

## 해결

거리 기반 운동은 거리, 근력 운동은 볼륨으로 시작한다. 그 외에는 소요 시간 또는 세션 수로 시작한다. 수동 기록에 활동 유형이 없으면 저장된 운동 정의와 기존 목록 분류 로직으로 판별한다. 분류가 모호한 기록에서는 실제로 저장된 거리나 완료한 가중 세트의 볼륨을 사용할 수 있다. 관련 기록의 조회 범위와 집계 방식은 기존 카드의 규칙을 따른다.

사용자가 지표를 바꾸면 선택한 지표가 기간 그래프와 A/B 공유에 함께 반영된다. 선택 지표의 관측값이 없으면 카드의 데이터 없음 상태에서 다른 지표를 선택할 수 있다.

## 회귀 방지

단위 검사에서 활동 유형과 저장된 수동 기록의 단서를 검사한다. 화면 검사에서는 지표 메뉴를 누르기 전에 첫 지표와 총합 단위를 확인하고, 이후 기간 전환과 공유 이미지의 지표를 확인한다. 테스트 실행은 운동별 거리·볼륨이 들어 있는 합성 기록을 사용한다.

기존 기능의 기본값 조정으로 구현 기록에 남긴다. 별도 신규 기능 공지는 추가하지 않는다.

[기본 지표와 공유 미리보기 실제 화면](../../design/phone-design-map/actual/workout-history-default-metrics-2026-12-24/index.html).
