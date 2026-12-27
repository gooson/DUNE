---
tags: [workout, watch, gps, cardio]
topic: 운동 중 실내외 전환
date: 2026-12-27
category: plan
status: approved
confidence: medium
related_solutions: [2026-10-29-cardio-atlas-real-location-and-achievements, 2026-12-01-watch-incline-first-viewport]
related_brainstorms: []
---

# 운동 중 실내외 전환

## Context
a0550eceb의 W23과 Watch 시작 화면은 환경을 선택하지만 W24와 Watch 세션은 시작할 때의 설정만 사용한다. [승인 시안](../design/layout-map/cardio-environment-switch-proposal.html)의 전환과 구간별 요약을 적용한다. Watch는 기존 수평 스와이프로 페이지를 바꾼다. 거리로 이동하는 시안용 버튼은 넣지 않는다.

## Requirements
시작할 때 두 환경을 선택할 수 있는 운동에만 표시한다. 확정 시점에 구간을 닫고 시간·거리·칼로리를 이어간다. 일시 정지 중에는 예약과 취소가 가능하며 재개할 때 반영한다. 실내에는 GPS 경로를 남기지 않는다. 실외로 돌아오면 경로를 끊고 다시 시작한다. 전환 전 기록은 변경하지 않는다.

## Approach
운동 전체의 실내 여부만 덮어쓰면 과거 경로와 경사도가 손상된다. 별개의 운동으로 저장하면 횟수와 요약이 중복된다. 단일 세션에서 활성 시간과 거리의 누적 기준점을 저장하고, 닫힌 구간은 불변으로 유지한다. 기존 ExerciseRecord의 유산소 프로필 데이터에 혼합 운동 전용 Codable 형식을 추가해 기존 머신·경사도 기록 및 SwiftData 스키마를 유지한다. Apple [HKWorkoutSession](https://developer.apple.com/documentation/healthkit/hkworkoutsession)과 경로 저장 제약을 확인한다.

## Affected Files
| 영역 | 파일과 변경 |
| --- | --- |
| 공통 | CardioEnvironment.swift, project.yml, ExerciseRecord.swift, WatchConnectivityModels.swift, DUNEApp.swift, WatchWorkoutRecordBuilder.swift의 저장과 동기화 |
| iOS | CardioSessionViewModel, LocationTrackingService, CardioSessionView, CardioSessionSummaryView와 기존 운동 상세 |
| Watch | WorkoutManager, WorkoutRouteRecorder, 회복 상태, Cardio 메인·거리, SessionSummaryView |
| 검증 | DUNETests, DUNEWatchTests, 양쪽 UI 테스트, Shared·Watch 문자열과 디자인 맵 |

## Implementation Steps
1. 공통 구간 모델을 작성하고 합계 보존·왕복·유효성 검사와 이전 데이터 디코딩을 확인한다.
2. iOS와 Watch 각각 센서 경계를 적용하고 저장과 전송에 구간 기록을 포함한다. 양쪽 로직 단위 테스트를 실행한다.
3. 기존 전환 표시와 확인·요약·상세, Watch 스와이프와 세 언어 문구를 연결한다.
4. 전용 기기에서 선택 테스트와 새 화면 캡처를 확인하고 리뷰·수정 후 전달한다.

## Edge Cases
취소·연속 전환·전환 직후 종료는 빈 구간을 남기지 않는다. GPS 허용 전 거리는 가능한 센서 값만 쓰며, 수신 시 중복 합산하지 않는다. 중단 후 늦은 위치 이벤트, 실내 경사도와 실외 고도, 마지막 환경이 실내일 때의 앞 경로 보존을 확인한다. 실패 시 원본과 미완료 범위를 유지한다.

## Test Strategy
scripts/build-ios.sh 및 scripts/test-unit.sh에서 구간, CardioSessionViewModel, 경로, Watch 운동 관련 selector만 실행한다. scripts/test-ui.sh 및 scripts/test-watch-ui.sh로 달리기·걷기, 전환 취소·확정, 일시 정지·재개, 스와이프, 종료 후 기록을 구분해 확인한다. iPhone, iPad, Duo 두 자세와 Watch는 영향받는 W24·W25·W27·W28 및 Watch 유산소 화면만 새로 기록한다. 사용자 공지 대상이며 실제 검증한 캡처와 시작 경로를 사용한다.
