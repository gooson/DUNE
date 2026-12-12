---
tags: [healthkit, permissions, workout-start, readiness, watchos, data-freshness]
category: architecture
date: 2026-12-12
severity: important
related_files:
  - DUNE/App/DUNEApp.swift
  - DUNE/Data/HealthKit/HealthKitManager.swift
  - DUNE/Presentation/Exercise/Components/WorkoutHealthAccessGate.swift
  - DUNE/Presentation/Activity/ActivityViewModel.swift
  - DUNE/Domain/UseCases/CalculateTrainingReadinessUseCase.swift
related_solutions:
  - 2026-03-11-launch-permission-deferral-stability.md
  - 2026-10-14-healthkit-limited-read-window.md
---

# Ask for Apple Health access in the workout context

## Problem

새 설치의 실행 흐름에서 HealthKit 권한이 먼저 열렸다. 준비도 카드에서 점수가 비면 사용자는 부족한 기록과 필요한 기간을 알 수 없었다. 운동 시작 전에 권한을 요청하려면 앱의 건강 데이터 조회와 운동의 로컬 시작을 각각 관리해야 했다.

## Solution

| 영역 | 변경 |
|---|---|
| iOS 시작 | 첫 운동에서 Apple 건강 연결을 제안한다. 건너뛰면 DUNE에서 기록을 시작한다. 연결을 선택하면 시스템 권한 처리가 끝난 뒤 시작 버튼을 기다린다. |
| 시스템 권한 | `requestWorkoutContextAuthorization()`은 요청이 정상 반환된 뒤 운동 쓰기 권한을 확인한다. 건강 기록 읽기 제공 여부는 조회 결과로 추정하지 않는다. |
| 건강 데이터 | 운동 시작에는 쓰기 권한 결과만 기다린다. 캐시와 최근 접근 범위 정리는 별도 작업에서 처리한다. 읽기 상태가 바뀌면 Today와 Activity가 새 요청을 시작한다. |
| 준비도 | `evaluate(input:)`가 같은 유효 기록에서 점수와 진행도를 계산한다. 심박 두 항목은 각각 7일치, 수면은 최근 7일 안의 유효 기록 한 번을 사용한다. |
| Apple Watch | 워치 자체 운동 시작 전 권한 확인 경로를 사용한다. |

## Prevention

- 권한 화면이 끝난 결과, 운동 쓰기 권한, 건강 데이터 조회 준비 상태를 독립적으로 확인한다.
- HealthKit 요청에서 실제로 노출되는 기록 범주를 연결 문구에 포함한다.
- 조회 지연이나 실패만으로 기존 위젯 및 시계열 점수를 빈 상태로 덮어쓰지 않는다.
- 신규 권한 상태는 XCTest의 합성 응답과 기기의 시스템 권한 화면을 각각 확인한다.
- 정확한 운동을 선택할 때 테스트에서 키보드를 닫고, 기존 운동 상세의 시작 동작을 사용한다.

## Lessons Learned

첫 운동의 권한 선택은 로컬 운동 시작과 분리해서 표시할 수 있다. 권한이 변경되는 동안 데이터를 보호하면서도 사용자를 계속 로딩 화면에 두지 않으려면 조회 준비 상태가 바뀔 때 뷰가 다시 로드되어야 한다. 수면과 심박은 요구 기간이 다르므로 점수 계산과 같은 검증 근거에서 안내 문구의 상태를 만들어야 한다.

## Verification

iPhone 18 Pro 6건, iPad 2건, Duo 접힘과 펼침 각 2건, Watch 3건의 UI 검사와 준비도·로딩 단위 테스트 37건이 통과했다. iOS는 합성 권한 응답을 사용했다. Watch는 시뮬레이터 운동 흐름으로 시작·진행·요약을 확인했다. 캡처와 기기별 범위는 [실제 앱 화면](../../design/phone-design-map/actual/workout-health-access-2026-12-12/index.html)에 보존했다.
