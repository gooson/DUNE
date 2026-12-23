---
topic: running-history-and-session-spacing
date: 2026-12-23
status: implemented
confidence: high
related_solutions: [2026-11-17-workout-detail-bottom-spacing]
related_brainstorms: []
---

# Implementation Plan: Running History and Session Spacing

## Context

달리기 상세(W27·W28)에서 종목별 전체 기록을 확인할 경로가 없고 근력 상세의 마지막 행은 하단 탭 바에 붙었다. 사용자가 요청한 두 동작을 함께 반영한다.

## Requirements

- 달리기 상세의 전체 세션 보기로 Apple 건강과 DUNE의 확인 가능한 전체 달리기 이력을 조회한다.
- 최근순 목록, 세션 수, 누적 기록 거리, 운동 날짜·시간·거리·페이스, 개별 상세 이동을 제공한다.
- 연결된 동일 세션은 기존 운동 목록의 중복 처리 기준을 적용한다. 읽기 작업이며 기존 기록을 수정하지 않는다.
- 마지막 콘텐츠에 DS.Spacing.xxl(24pt)을 적용하고 기존 근력 이력 진입을 유지한다.
- 영향받는 iOS/iPadOS/Duo 화면의 실제 앱 캡처와 레이아웃 맵을 유지한다.

## Approach

기존 ExerciseTypeDetailView는 기간 제한과 최근 10개 세션 제한이 있어 전체 기록 용도에 부적합하다. 기존 WorkoutQueryService의 HealthKit 쿼리 구조에 running predicate를 추가하고, 기존 ExerciseListItem 및 WorkoutSummary+Dedup을 재사용한다. W26에 달리기 전용 이력 변형을 추가한다. 상세 화면의 공통 행 레이아웃과 기존 strength 이력 동작을 재사용하며 W28에서 검증한 하단 padding 패턴을 W27에도 적용한다.

| 접근 | 장점 | 한계 | 결정 |
|---|---|---|---|
| 운동 유형 통계 화면 재사용 | 기존 기간별 그래프 | 전체 목록 제한 | 별도 이력 진입 유지 |
| 날짜별 전체 운동 조회 후 필터 | 단순 | 다른 종목도 전량 조회 | HealthKit running predicate 사용 |
| 종목별 이력 화면 | 직접 탐색, 공통 dedup | 별도 화면 필요 | 채택 |

## Affected Files

- DUNE/Data/HealthKit/WorkoutQueryService.swift — 전체 달리기 조회.
- DUNE/Presentation/Exercise/RunningHistoryView.swift — 달리기 이력 및 공통 세션 링크.
- DUNE/Presentation/Exercise/ExerciseSessionDetailView.swift, HealthKitWorkoutDetailView.swift — 진입 및 24pt 끝 여백.
- DUNE/App/TestDataSeeder.swift, DUNE/Data/Services/SimulatorAdvancedMockData.swift — 합성 기록.
- DUNEUITests/Full/CardioWorkoutDetailUITests.swift — 사용자 경로와 레이아웃 검사.
- DUNE/DUNE.xcodeproj/project.pbxproj — 신규 Swift 파일 등록.
- docs/design/layout-map W26/W27/W28, docs/design/phone-design-map — 실제 화면과 검증 출처.

## Implementation Steps

1. 조회 및 중복 처리: HealthKit 유형별 전체 기간 조회를 추가하고 existing dedup 규칙 적용. 오래된 기록과 연결된 중복을 합성 UI fixture로 확인한다.
2. 화면과 진입: W27·W28 달리기 상세에서 전체 세션 보기, 이력 행에서 상세로 이동 및 복귀. 기록 없는 경우, 조회 중 및 실패/재시도 상태를 구분한다. 근력은 기존 ExerciseHistoryView를 계속 사용한다.
3. 레이아웃: 끝 여백 24pt, 넓은 화면 및 접근성 글자 크기에 대응한다. 행 전체 tap target을 보장한다.
4. 프로젝트·지도·검증: Xcode target 등록, W26/W27/W28 레이아웃과 실제 PNG 갱신. 필요한 선택 UI와 source hash 및 receipt 확인.

## Edge Cases and Risks

| Case | Handling |
|---|---|
| 30일 이전 달리기 | 날짜 제한 없는 조회, 90일·120일 fixture |
| 연결된 수기 기록 | 기존 dedup 기준, 동일 HealthKit ID 중복 제외 |
| 종목 ID 없는 running | resolvedActivityType 및 로컬 목록 규칙 활용 |
| 누락 거리 또는 페이스 | 값이 유효할 때 표시, 기록은 유지 |
| HealthKit 조회 오류 | 수기/현재 기록을 유지하고 오류 및 retry 표시 |
| 컴팩트 시트 또는 iPad inspector, Duo 레일 | 기존 presentation ownership과 화면별 BackButton |
| 마지막 행이 탭 바에 인접 | content-end padding 24pt, 실제 프레임 검사 |

## Testing Strategy

- 앱과 테스트 타깃을 컴파일한 선택 XCTest receipt를 소스 해시와 대조한다. 동일 내용의 중복 build는 필요하지 않다.
- iPhone: testAllRunningSessionsIncludeOlderAndLocalRecordsWithoutDuplicates, testLocalRunningHistoryLinkWithoutDefinitionID, testStrengthSessionHistoryLinkSpacingFromRecentActivity.
- iPad 및 Duo 각 자세: 달리기 이력과 testStrengthSessionHistoryLinkHasBottomSpacing. 최초 UI 실패 후 행 전체 hit area 및 Duo 시스템 BackButton 탐색을 수정하여 영향을 받은 selector를 재실행했다.
- 기존 합성 UI는 목록 수·누적 거리·과거 기록·중복 제외·개별 상세 접근을 검증한다. 실제 HealthKit 계정, 한국어 다크 모드 및 별도 MAX 글씨는 미검증 범위로 기록한다.
- 현재 변경과 기존 receipt 내용이 달라지는 경우 영향 selector만 재실행한다. 사용자가 요청하지 않은 전체 로컬 회귀는 범위에 넣지 않는다.

## Confidence Assessment

High. 기존 공통 중복/디자인 패턴을 사용하며 4개 기기/자세의 실제 앱 화면과 선택 검사 결과를 보존한다. HealthKit 권한·실계정 데이터 대신 합성 기록을 사용했다.

## Review and Resolve

5개 리뷰 관점과 품질 검토에서 전체 기록 분류 성능, 시간 중복 후보 스캔, 초기 기록 수명, 세트 거리·시간, legacy 종목 판독, 정확 연결된 로컬 측정값 보완을 수정했다. 타임 버킷은 120초 미만의 기존 조건을 보존한다. 합성 오류·재시도 계약 결과 4건·26km를 독립 검사했다.

최종 코드 28da9656의 관련 단위 검사 31개 및 iPhone 선택 UI 4개 통과. 기존 21장과 리뷰 보완 후 새 iPhone PNG 8장의 출처는 `docs/design/phone-design-map/actual/running-history-2026-12-23/capture-index.json`에 보존된다. 리뷰 보완 후 다른 기기에서 별도 재실행은 하지 않았다.
