---
tags: [healthkit, cardio, workout-history, split, interval, chart-order, swiftui]
category: architecture
date: 2026-12-05
status: implemented
severity: minor
related_files: [DUNE/Domain/Models/CardioWorkoutDetail.swift, DUNE/Data/HealthKit/CardioWorkoutDetailQuery.swift, DUNE/Presentation/Exercise/CardioWorkoutDetailSection.swift]
---

# 유산소 기록의 구간과 차트 순서

## Problem

DUNE의 완료 기록과 HealthKit 기록에서 운동 요약, 경로, 심박은 별도 소스로 저장된다. 전체 거리와 시간을 나눠 구간을 만들면 페이스 변화나 일시정지 시점을 잘못 표시한다. 화면마다 차트 순서를 기억하면 같은 종목의 다른 기록에 설정이 이어지지 않는다.

## Solution

- 운동에 실제로 연결된 거리 샘플의 시간 범위로 스플릿을 나눈다. 전체 운동을 덮는 단일 요약 샘플은 구간 타이밍으로 쓰지 않는다. 대체 GPS 경로에서는 기록이 끊긴 곳마다 스플릿을 끊는다.
- HealthKit 랩과 구간 이벤트를 따로 표시한다. 구간의 활동 시간과 평균 심박은 기록 경계와 일시정지 구간을 반영한다. 심박 표본이 없으면 해당 값은 표시하지 않는다.
- 지도와 세부 지표가 기존 CardioAtlas 경로 조회 결과를 공유한다. 선호 순서는 종목별 로컬 설정에 첫 지표의 ID만 보존하고 기본 순서와 유효한 후보에서 전체 배열을 복원한다.
- W27과 W28은 같은 지표·구간 섹션을 사용한다. 같은 상세 패널에서 구간을 펼치고, 별도 편집 시트에서 저장 또는 취소한다.

## Prevention

구간 집계에는 전체 요약, 부분 거리, GPS 단절, 일시정지, 마지막 분량, 구간 경계의 심박 샘플을 따로 검증한다. 시뮬레이터의 화면 크기에 의존하지 말고 상세 패널의 사용 가능 너비와 구간 요소의 실제 프레임을 확인한다.

## Lessons Learned

경로 지도와 고도 차트의 표시는 같은 경로를 읽어야 일관된다. 차트 순서 저장에는 원본 운동이나 헬스 데이터 저장소 변경이 필요 없다. HealthKit의 0초 랩 이벤트는 이전 랩 끝부터 범위를 복원한다. [Apple의 랩 이벤트 규칙](https://developer.apple.com/documentation/healthkit/hkworkouteventtype/lap)
