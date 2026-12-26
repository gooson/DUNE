---
topic: next-set-release
date: 2026-12-26
status: approved
confidence: medium
related_solutions: [architecture/2026-09-27-rpe-aware-progression.md, general/2026-12-12-watch-rest-adjustment.md]
related_brainstorms: [2026-03-12-watch-rpe-auto-estimation.md]
---

# 다음 세트 추천 출시 검증

## Context

기존 [구현 계획](2026-12-26-next-set-coaching.md)의 워치 우선 기능을 6890486aa에서 검증한다. 기기 간 요청, 실제 모델 평가, 입력 및 저장 결과를 각각 확인한다. 기준은 origin/main 0208f44cf다.

## Requirements

작업 세트 종료 후 같은 종목의 과거 기록과 RPE를 비교하고 중량·횟수와 이유를 표시한다. 적용은 지정한 다음 세트에 한정한다. 휴식 종료, 수동 수정, 새로운 RPE가 먼저 도착하면 오래된 응답을 폐기한다.

## Approach

기존 WorkoutProgressionService와 검증된 후보를 유지한다. 모델이 수치를 자유 생성하는 방식은 장비 단위와 기존 감량 정책을 보장하기 어려워 제외했다. 워치의 수동 중량과 추천값을 분리하고 iPhone에서는 대상 세트 입력을 다시 비교한다.

## Affected Files

| 파일 | 책임 |
|---|---|
| NextSetCoach.swift, NextSetCoachService.swift | 후보, 과거 기록, RPE 출처 |
| WatchSessionManager.swift, WatchConnectivityManager.swift | 요청 및 응답 |
| MetricsView.swift, RestTimerView.swift, SetInputSheet.swift, WorkoutManager.swift | 워치 휴식과 입력, 목표 |
| WorkoutSessionView.swift, WorkoutSessionViewModel.swift | iPhone 표시와 적용 |
| WatchSetRPEEntryUITests.swift, ActivityExerciseRegressionTests.swift, WorkoutSessionViewModelTests.swift, WorkoutProgressionServiceTests.swift, AIFeatureEvaluationTests.swift | 검증 |
| Shared·Watch 문자열 카탈로그, 디자인맵, 구현 기록 | 번역, 실제 화면 및 공지 |

## Implementation Steps

1. 작업 세트와 다음 목표의 수명, 입력 변경, 추정 RPE를 점검한다. 단위 테스트에서 수동 수정 후 적용 차단을 확인한다.
2. 워치와 iPhone의 기존 세션 경로에서 적용·유지를 점검한다. 시안과 실제 화면을 대조하고 변경 상태를 캡처한다.
3. 리뷰에서 발견된 문제를 해결하고 바뀐 범위의 검증을 갱신한다.

## Edge Cases

마지막 세트, 준비 세트, 무중량, 이전 기록 없음, 추정 RPE, 빠른 건너뛰기, 연결 실패, 늦은 응답, 사용자 수정, 단위 변경을 확인한다.

## Testing Strategy

Xcode 27.3에서 전용 시뮬레이터를 순차 사용한다. 기존 79건과 UI 증거의 입력 일치 여부를 확인하고 누락·변경 범위를 검증한다. 단위는 WorkoutProgressionServiceTests, WorkoutSessionViewModelTests, NextSetCoachEvaluationTests로 한정한다. 워치 46mm는 WatchSetRPEEntryUITests, iPhone은 ActivityExerciseRegressionTests의 추천 경로를 선택한다. 한국어 고정 응답 UI와 실제 모델을 구분한다. 기본 검증 ID는 coach-build, coach-unit, coach-watch, coach-phone이다.

## Risks

세트 간 값 전파, 사용자 입력 덮어쓰기, 모델의 근거 오해, 연결 불가가 주요 위험이다. 시뮬레이터에서 확인 가능한 동작을 우선 검증하고 실제 페어링, 백그라운드 전송과 실기기 추론은 별도 한계로 기록한다.

## Confidence Assessment

중간. 기존 테스트가 후보 및 적용을 검증했고 실제 기기 간 전달은 확인되지 않았다.
