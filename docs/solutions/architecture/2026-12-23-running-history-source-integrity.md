---
tags: [workout-history, running, healthkit, swiftdata, deduplication, swiftui, performance, ui-testing]
category: architecture
date: 2026-12-23
severity: important
related_files: [DUNE/Presentation/Exercise/RunningHistoryView.swift, DUNE/Presentation/Exercise/ExerciseSessionDetailView.swift, DUNE/Presentation/Exercise/HealthKitWorkoutDetailView.swift, DUNE/Presentation/Shared/Extensions/WorkoutSummary+Dedup.swift, DUNE/Presentation/Shared/Models/ExerciseListItem.swift, DUNE/Data/HealthKit/WorkoutQueryService.swift]
related_solutions: [2026-11-17-workout-detail-bottom-spacing]
---

# 달리기 전체 이력의 조회·중복·측정값 정합성

## Problem

달리기 기록 상세에는 전체 종목 이력 진입점이 없었다. 근력 상세의 마지막 전체 세션 행은 하단 탭 바에 붙어 있었다. 기존 운동 유형 통계의 세션 목록은 짧은 기간과 10개 기록으로 제한되어 있어 장기간 기록의 이력을 표시하기 어려웠다.

리뷰에서는 전체 이력에서 임시 초기 HealthKit 기록을 계속 추가하는 문제, 종목 분류를 위해 모든 운동의 완료 세트를 구체화하는 문제, 두 소스의 거리·시간을 단일 기록으로 합칠 때 유효한 로컬 값이 누락되는 문제를 확인했다.

## Solution

- `WorkoutQueryService.fetchRunningWorkouts`는 HealthKit의 running workout predicate로 전체 기간 조회를 수행한다. 성공한 조회만 현재 결과를 교체하고, 최초 로딩이나 실패 중에는 확인 가능한 초기 기록과 로컬 기록을 보여준다.
- `ExerciseListItem.manualActivityType`을 경량 분류에 재사용하고, 표시되는 달리기 기록만 DTO로 만든다. 정의가 없는 이전 기록은 저장된 운동 유형·정의 ID·이름으로 분류한다.
- `WorkoutSummary+Dedup`에서 정확히 연결된 HealthKit ID와 tombstone 규칙을 보존한다. 앱 생성 운동의 날짜 근접 fallback은 120초 버킷과 인접 버킷을 사용하고 실제 `abs(interval) < 120` 조건을 유지한다. 다른 링크 ID나 외부 앱 기록에는 근접 중복을 적용하지 않는다.
- 세트에 저장된 유효 거리와 시간이 있으면 로컬 기록에 반영한다. HealthKit의 거리·페이스 누락 시 유일한 정확한 ID 연결을 통해 로컬 측정값을 보완한다. 신규 화면에서 기록별 날짜와 시간·거리·페이스, 세션 수와 확인된 누적 거리를 알 수 있다.
- 화면 수명에 연결된 재시도 및 요청 ID로 최신 로딩 응답을 식별한다. 기록 행 전체에 contentShape를 적용해 중앙 터치로도 상세에 진입한다.
- W27/W28 마지막 콘텐츠의 DS.Spacing.xxl(24pt) 여백은 시스템 안전 영역과 함께 적용한다. W27·W28 달리기 링크와 근력의 기존 W26 진입 경로를 유지한다.

## Prevention

- 조회 성공 결과에서 삭제된 레코드를 초기 임시 데이터로 복원하지 않는다. 성공한 빈 배열과 최초 미로딩 상태도 구분한다.
- 전체 이력에는 가벼운 분류와 시간 범위 인덱스를 사용한다. 평균 페이스 및 누적 거리를 계산할 때 HealthKit과 로컬 세트의 단위를 검증하고 연결 ID가 정확할 때만 보완한다.
- 실제 사용자 진입 경로의 마지막 행 전체 프레임을 측정한다. Duo 시스템 BackButton은 사이드 레일에서도 탐색한다.
- 신규 앱 상태의 오류·성공 전환을 독립 합성 fixture로 검사한다. 정상 이력 fixture의 기록 4건·31.20km를 바꾸지 않는다.

## Lessons Learned

이력 화면은 최신 조회 결과와 임시 상세 데이터를 서로 다른 상태로 관리해야 한다. 앱과 건강 앱에 같은 세션이 저장되면 세션 개수와 측정값의 출처를 함께 고려한다. 기간 제한이 없는 가시성 함수에는 전체 기록 수의 영향이 있으므로 후보군을 시간·종목으로 먼저 좁히고, 실제 표시되는 행만 구체화하는 것이 적절하다.

새 전역 규칙 및 CLAUDE.md 변경은 필요하지 않다. 기존 SwiftUI hit area, HealthKit·SwiftData 규칙을 적용했다.

## Verification

- 최종 코드 `28da9656`: 관련 단위 XCTest/Swift Testing 31개, 4개 suite 통과. 최종 전용 iPhone 17(iOS 27.3)의 선택 UI 4개 통과. 재시도 후 4건·26km, 완료 세트 25분·5km·5:00/km, 정확 연결된 8km 보완과 마지막 행 탭을 확인했다.
- 초기 iPhone/iPad/Duo 접힘·펼침의 선택 UI 9개 통과 및 21장 원본을 기준 증거로 유지한다. 최종 iPhone의 원본 8장과 소스 해시, 검사 출처를 [실제 디자인맵](../../design/phone-design-map/actual/running-history-2026-12-23/index.html)에 추가했다.
- 초기 리뷰 P1 1건과 P2 6건을 해결했다. P3 재시도 및 로딩 경쟁, bounce는 수정했다. 작은 글씨에서 별도 44pt 확인, 오래된 합성 HK 운동 상세 데이터 fixture, native HK의 미래 시각 경계는 후속 개선 사항이다. 실제 HealthKit 계정과 물리 기기의 데이터는 이번 합성 검증에서 확인하지 않았다. 관련된 TODO 파일은 없었다.
