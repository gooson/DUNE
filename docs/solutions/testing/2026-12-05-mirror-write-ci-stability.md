---
tags: [github-actions, swift-testing, swiftdata, health-snapshot, concurrency]
date: 2026-12-05
category: testing
status: implemented
related_files:
  - .github/workflows/test-unit.yml
  - DUNE/Data/Services/MirroringSharedHealthDataService.swift
  - DUNETests/MirroringSharedHealthDataServiceTests.swift
---

# 건강 스냅샷 미러 테스트와 CI 실패 진단 안정화

## Problem

- [iOS Unit Tests](https://github.com/gooson/DUNE/actions/runs/47374391103)에서 동기화 OFF → ON 전환 뒤 새 미러 행이 확인되지 않았다. 테스트는 백그라운드 쓰기를 시작한 뒤 최대 15초 동안 행 수를 조회했고, 시간이 지나면 쓰기 완료 여부를 알 수 없는 상태에서 저장 결과를 검사했다.
- [체크아웃이 실패한 Unit Tests](https://github.com/gooson/DUNE/actions/runs/44792577136)에서는 전용 worktree가 생성되지 않았다. 진단 단계가 해당 경로를 작업 디렉토리로 사용하면서 별도의 오류가 추가됐다.

## Solution

`MirroringSharedHealthDataService`는 조회 결과와 예약한 저장 작업을 함께 반환할 수 있다. 앱의 일반 조회는 스냅샷을 바로 반환한다. 테스트는 ON에서 실제 저장 작업이 완료된 뒤 기존 행과 새 행을 조회하고, OFF에서 저장 작업이 예약되지 않는 것을 확인한다.

Unit Tests는 전용 worktree가 생성된 경우에 시뮬레이터 상태를 수집하고 결과를 업로드한다. 테스트가 실패한 경우에도 전용 worktree가 있으면 진단을 수집한다.

## Prevention

- 비동기 저장의 결과를 검사할 때는 저장 작업의 완료를 기다린 뒤 새 `ModelContext`에서 결과를 조회한다.
- 실패 시 실행되는 CI 단계가 앞 단계의 파일이나 디렉토리를 사용하면 해당 단계를 실행할 조건에 생성 결과를 포함한다.
