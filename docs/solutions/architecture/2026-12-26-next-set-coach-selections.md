---
tags: [watchOS, WatchConnectivity, FoundationModels, RPE, workout, stale-response]
category: architecture
date: 2026-12-26
severity: important
related_files:
  - DUNE/Domain/UseCases/NextSetCoach.swift
  - DUNE/Data/Services/NextSetCoachService.swift
  - DUNEWatch/Views/MetricsView.swift
  - DUNE/Presentation/Exercise/WorkoutSessionViewModel.swift
related_solutions: [architecture/2026-09-27-rpe-aware-progression.md, general/2026-12-12-watch-rest-adjustment.md]
---

# 휴식 중 다음 세트 선택과 RPE 변경

## Problem

같은 운동에서 워치 응답이 휴식 끝에 도착하는 순서에 따라 다음 입력에 채워진 횟수가 달라졌다. iPhone의 유지 버튼은 다음 입력값을 검증하기 전에 선택을 확정했다. 모델이 고른 과거 기록도 바로 직전 운동처럼 표시됐다.

### Root Cause

추천의 도착과 선택을 같은 상태로 처리했다. 다음 목표 횟수만 비교하면 사용자가 편집한 실제 횟수와 변경된 세트를 구별할 수 없었다.

## Solution

| 파일 | 변경 | 이유 |
|---|---|---|
| NextSetCoach.swift | 요청 ID, 대상 세트 ID, 입력값, 장비 단위로 후보 검증 | 변경된 목표에 오래된 추천을 적용하지 않도록 한다. |
| NextSetCoachService.swift | 같은 종목의 이전 8개 기록에서 같은 세트 번호를 찾고 모델이 후보와 비교 기록을 선택 | 실제 기록에서만 근거를 표시한다. |
| MetricsView.swift | 휴식이 끝날 때 선택한 목표만 적용하고 새 RPE로 이전 응답을 무효화 | 수동 입력과 선택한 계획을 보호한다. |
| WorkoutSessionViewModel.swift | 유지와 적용 모두 현재 요청과 대조 | 선택 표시와 다음 세트의 실제 값을 일치시킨다. |

### Key Code

워치에서 `coachRequest?.id == request.id`와 `waitingForCoach`를 함께 확인한다. `handleRestComplete`에서 `chosenTarget`이 있을 때만 값을 반영한다. iPhone은 `coachRequest(after:unit:id:)`를 다시 만들어 기존 요청과 일치하는지 확인한다.

## Prevention

- [ ] 목표를 못 채운 작업 세트에서 RPE 9를 입력하고 적용·유지·취소·무선택을 각각 비교한다.
- [ ] 기존 목표를 유지하면서 실제 반복 수만 편집하고 오래된 추천이 거부되는지 확인한다.
- [ ] 추정 RPE를 직접 기록으로 취급하지 않고 모델 응답을 허용된 후보와 대조한다.

## Lessons Learned

한국어 워치 46mm에서 40kg 8회 목표를 7회로 마치고 RPE 9를 입력했다. 적용하면 37.5kg 7회, 유지하면 40kg 8회가 표시됐다. 취소하거나 선택하지 않으면 기존 입력과 기본 감량 제안을 확인할 수 있었다. iPhone 17에서 유지와 적용을 각각 검증했다.

코드 기준 `67ce89d0b`에서 `coach-build` 성공, `coach-unit` 80건 통과, `coach-watch` 5건과 `coach-phone` 2건 통과. 실제 모델은 단위 평가에서 호출했고 UI에서는 고정 응답을 사용했다. 실물 페어링과 지연 응답은 미검증이다. [화면과 출처](../../design/phone-design-map/actual/next-set-coach-2026-12-26/index.html)

## 새 기능 공지 후보

다음 세트 추천은 사용자 조작이 추가되어 공지 대상이다. 버전은 릴리스에서 확정한다. 워치에서 근력 운동 중 세트를 완료하고 휴식 타이머 아래의 추천을 누른다. 비교를 보고 적용하면 다음 세트에 반영된다. iPhone은 운동 세션에서 세트를 완료하고 휴식 화면의 추천 카드를 사용한다. 연결이 끊기면 기존 중량 제안을 사용할 수 있다. 화면별 캡션과 대체 텍스트는 위 갤러리에 있다.
