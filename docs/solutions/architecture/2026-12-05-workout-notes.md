---
tags: [swiftdata, workout, watchconnectivity, exercise-note, reflection, backup]
category: architecture
date: 2026-12-05
severity: important
related_files:
  - DUNE/Data/Persistence/Models/ExerciseNoteRecord.swift
  - DUNE/Data/Persistence/Models/PendingWorkoutReflection.swift
  - DUNE/Data/Persistence/AppOwnedBackup.swift
  - DUNE/App/DUNEApp.swift
related_solutions:
  - ../general/2026-03-08-watch-template-sync-background-request.md
---

# 종목 메모 재사용과 늦게 도착한 Watch 운동의 회고 보존

## Problem

기구 설정은 종목을 다시 할 때 필요하고, 회고는 특정 운동 시점의 기록이다. 하나의 HealthKit 운동에 여러 근력 기록이 연결될 수도 있다. HealthKit 보관 정보가 iPhone에 먼저 도착하면 연결할 SwiftData 운동이 아직 없다.

## Solution

- 재사용할 메모는 종목 정의 ID로 조회한다. 같은 ID의 후보가 여러 개면 갱신 시각과 UUID 순서로 결정한다. 빈 최신 행은 이전 값이 다시 나타나는 것을 막는다.
- 회고는 기존 운동의 memo를 사용한다. 완료 화면에서 이번 세션에 포함된 기록 ID를 확정하고 변경한 메모와 회고를 한 번에 저장한다.
- Watch 보관 정보에서 작성한 회고는 보관된 운동 UUID와 HealthKit UUID를 함께 갖는 초안으로 저장한다. 편집 중인 초안과 사용자가 저장을 누른 회고를 구별한다. 실제 운동과 제출된 회고를 연결할 때는 기존 회고와 충돌하는지 확인하고, 연결과 초안 제거를 같은 transaction으로 처리한다.
- V21은 이전 모델에 두 엔티티를 추가한다. 백업 복원기는 이전 전체 테이블 목록과 현재 전체 목록을 각각 허용한다. 그 밖의 테이블 누락이나 알 수 없는 테이블은 복원을 중단한다.
- Watch의 세트 화면에는 재사용할 종목 메모만 전달한다. 큰 운동 목록은 파일 전송과 내용 해시로 연결하며, Watch는 마지막으로 받은 전체 목록을 보호된 파일에 보관한다. 현재 앱 저장소는 로컬 SwiftData를 열며 Watch 데이터 전달은 WatchConnectivity가 담당한다.

## Prevention

가상 두 운동이 같은 HealthKit ID를 공유하는 조건, 기기 연결 전 입력, 제출 전후 재시작, 같은 데이터 반복 수신을 따로 검사한다. 과거 백업 복원 후에는 기존 회고와 세트가 남아 있는지 확인하고, 변경된 모델을 다시 열어 종목 메모와 초안을 각각 조회한다. Watch 파일이 먼저 도착하는 경우와 이전 해시 파일이 늦게 도착하는 경우에도 최신 메모를 유지해야 한다. [Apple WatchConnectivity 전송 동작](https://developer.apple.com/documentation/watchconnectivity/transferring-data-with-watch-connectivity)
