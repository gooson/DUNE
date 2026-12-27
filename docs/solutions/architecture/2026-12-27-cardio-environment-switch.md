---
tags: [cardio, watchOS, HealthKit, CoreMotion, SwiftData, GPS, indoor, outdoor]
category: architecture
date: 2026-12-27
severity: important
related_files:
  - DUNE/Domain/Models/CardioEnvironment.swift
  - DUNE/Presentation/Exercise/CardioSession/CardioSessionViewModel.swift
  - DUNEWatch/Managers/WorkoutManager.swift
  - DUNEWatch/Managers/WorkoutRouteRecorder.swift
  - DUNE/Data/Persistence/Models/ExerciseRecord.swift
related_solutions: [2026-12-24-activity-workout-period-history.md]
---

# 운동 도중 실내외를 바꿔도 앞 구간을 유지하는 방법

## Problem

달리기를 시작한 뒤 실내 러닝머신으로 옮기거나 다시 밖으로 나갈 수 있다. 운동 전체에 마지막 환경을 적용하면 앞 구간의 거리 출처, 경사도와 경로를 구분할 수 없다. 일시 정지 중의 선택을 즉시 적용하면 쉬는 동안 빈 구간이 생길 수 있다.

### Symptoms

- GPS가 늦게 잡히면 그 전에 추정한 거리가 사라지거나 두 번 더해질 수 있다.
- 실외로 복귀할 때 직전 실외 구간의 마지막 점과 복귀 지점이 연결될 수 있다.
- 직전 보행 샘플을 나중에 받아도 새 구간에 넣을 수 없다.

### Root Cause

운동 전체의 누적 시계, 모션 센서의 활성 구간과 운동 환경의 구간은 각각 다른 시점에 바뀐다. Watch의 재개 요청과 실제 HealthKit 재개 시각도 다를 수 있다.

## Solution

### Changes Made

1. 시작할 때 양쪽 환경을 선택할 수 있는 운동에서만 전환을 제공한다. Watch 달리기는 거리 화면에서 시작해 좌우로 쓸어 화면을 옮긴다. 환경을 바꿔도 선택된 페이지를 유지한다.
2. 확인할 때까지 현재 환경을 유지한다. 일시 정지 중에는 재개 예약만 바꾸고, 취소하거나 종료하면 예약을 버린다. Watch에서 실제 재개는 HealthKit의 running 이벤트 시각을 따른다.
3. 같은 운동에 활성 시간과 거리의 차이로 구간을 쌓는다. 실내 구간에서만 경사도를 집계하고, 실외로 돌아올 때 새 경로를 시작한다. Watch에서는 한 세션과 빌더를 유지하고 새 활동을 시작한다.
4. iPhone은 전환·정지 경계까지 모션을 다시 조회한다. 아직 반영하지 않은 차이만 원래 구간에 귀속한다. GPS를 이미 쓴 활성 구간의 늦은 거리는 중복을 막기 위해 제외한다. 조회가 실패하거나 2초를 넘기면 마지막 수신값을 유지한다.
5. 저장 시 구간 합계와 전체 운동을 대조한다. 혼합 구간만 기존 유산소 프로필 데이터에 별도 형식으로 담는다. 기존 머신·경사도 데이터와 이전 Watch 페이로드를 지원한다. Watch 경로 복구 캐시는 닫힌 실외 구간을 담으며, 진행 중인 구간의 마지막 미저장 좌표는 비정상 종료 시 유실될 수 있다.

### Key Code

`CardioEnvironmentTimeline.switchNow`가 경계를 닫고 `segments`는 현재까지의 구간을 계산한다. `CardioSessionViewModel.reconcileMotion`은 누적 센서 기준값을 건드리지 않고 원래 구간을 보정한다. `ExerciseRecord.environmentSegments`는 유효한 혼합 기록만 저장하며 상세 화면과 Watch 전송이 같은 값을 읽는다.

## Prevention

### Checklist Addition

- [x] 반복 전환, 예약 취소, 정지 상태 종료, 지연 보행, GPS 중복, 경사도와 경로 복구를 각각 검사한다.
- [x] Watch에서 거리·시간 화면 스와이프, 실내 전용 버튼의 노출과 저장된 구간 순서를 확인한다.
- [x] iPhone에서 새 기록을 다시 열고, 기존 운동에는 임의의 구간이 붙지 않는지 확인한다.
- [ ] 실물 Watch의 HealthKit 센서 전환과 실제 GPS 이동, 페어링 기기의 실시간 전달은 시뮬레이터 결과와 구별한다.

## Lessons Learned

확인창을 처음 여는 순간의 위치 권한을 요청 객체에 담는다. 표시 여부와 안내 정보를 서로 다른 상태로 두면 최초 확인창이 이전 권한을 읽을 수 있다. 테스트 앱과 시스템 권한 창은 서로 다른 언어로 표시될 수 있다.

## 새 기능 공지 후보

공지 대상이다. 릴리스 버전은 아직 정해지지 않았다. [실제 화면과 캡처 출처](../../design/phone-design-map/actual/cardio-environment-2026-12-27/index.html)를 함께 검토한다. 테스트용 기록을 사용한 화면이다.

**운동 중 실내외 전환**

달리기나 걷기를 시작한 뒤 화면 위의 실내 또는 실외 버튼을 누르세요. 전환을 확인하면 그때부터 새 구간을 기록해요. 쉬는 중이라면 운동을 재개할 때 바뀌어요. 워치에서는 화면을 좌우로 쓸어 시간과 거리를 볼 수 있어요. 운동을 마치면 한 기록에서 구간별 시간과 거리를 확인할 수 있어요.
