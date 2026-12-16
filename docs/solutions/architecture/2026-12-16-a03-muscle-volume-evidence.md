---
tags: [activity, muscle-recovery, training-volume, workout-archive]
category: architecture
date: 2026-12-16
severity: important
related_files: [DUNE/Presentation/Activity/ActivityViewModel.swift, DUNE/Presentation/Activity/MuscleMap/MuscleMapEvidence.swift, DUNE/Presentation/Activity/MuscleMap/A03MuscleEvidenceViews.swift]
related_solutions: [2026-09-26-fatigue-volume-double-counting.md, 2026-02-27-muscle-map-volume-mode-integration.md, 2026-12-16-training-readiness-factor-evidence.md]
---

# 근육 회복 추정과 완료한 세트의 기록 연결

## 문제

### 증상과 원인

A03의 기존 피로도와 주간 세트는 목적에 따라 운동의 기여량을 환산한다. 같은 숫자를 원본 볼륨으로 표시하면 보조근의 가중치, 운동 시간으로 계산한 피로, HealthKit에 남은 운동 요약과 사용자가 기록한 완료 세트의 합계가 섞인다. 기간을 바꿀 때 읽을 수 없는 과거 기록이 0처럼 보일 수도 있다.

## 구현

### 변경 지점

| 변경 지점 | 계약 |
| --- | --- |
| `ExerciseRecordSnapshot`, `FatigueCalculationService` | 기존 식을 사용하고 회복 근거에 출처 ID와 계산 시각을 전달한다. 상세는 같은 계산이 읽은 기록을 원본 ID로 찾는다. |
| `ActivityViewModel` | 로컬과 HealthKit 기록을 읽기 전용 값으로 변환한다. 삭제 표시, 연결 운동 ID와 archive 원본 UUID를 적용한다. 연결 로컬에 세트가 없으면 기존 DUNE 보관 세트가 대체한다. |
| `MuscleMapEvidence` | 오늘을 포함한 7·14·28일의 완료 세트를 중량 × 반복으로 계산한다. 완료 워밍업을 포함하고 미완료는 합산에서 제외한다. 여러 부위가 같은 운동에 연결되면 각 부위에서 운동 전체 기록을 볼 수 있다. |
| `MuscleMapDetailView` | 지도와 텍스트 선택을 연결한 뒤 회복 근거, 기간별 실제 볼륨, 원본 세트를 Activity 탐색 안에 표시한다. 표시 기간과 근육을 복귀 후 유지한다. |

### 읽을 수 있는 기간

중량 없이 저장된 반복 횟수는 읽을 수 있는 횟수로 표시한다. 운동 종류·장비 정보가 맨몸 운동을 확인해 줄 때만 맨몸으로 표시한다. 원본 세트가 없는 운동과 근육 미지정 운동은 실제 볼륨에서 구분한다. 이전 기록의 열람 시작일이 선택 기간을 덮을 때에만 확인된 0을 표시한다. 읽기 제한이나 읽기 범위가 확인되지 않으면 확인할 수 있는 세트를 표시하고 범위가 일부임을 알린다. [Apple HealthKit 데이터 접근 안내](https://developer.apple.com/documentation/healthkit/authorizing-access-to-health-data?changes=_1_2&language=objc)

회복 추정 설명의 보조근 비율은 피로 계산이 사용하는 계수를 읽어 시스템의 지역별 백분율 형식으로 표시한다. 영어·한국어·일본어 문장에는 형식이 적용된 값을 끼워 넣는다.

## 재발 방지

- 완료 세트·미완료 세트, 날짜 경계, 제한 기간, 무중량, 매핑 없음, 동일 archive UUID, 로컬 세트 누락을 합성 자료로 검사한다.
- 근육 선택, 가슴의 14일 선택, 원본 세트 상세, 뒤로 이동 후 같은 선택과 회복 근거를 iPhone, iPad와 Duo에서 확인한다. 휴대폰의 내비게이션 바와 Duo의 오른쪽 뒤로 버튼이 각각 같은 탐색을 수행한다.
- 피로를 계산한 시점의 기록을 연결하고, 더 넓은 날짜를 선택하면 읽기 범위를 그 기간과 다시 대조한다. 화면 스크롤 식별자와 동작 식별자는 접근성 그룹이 서로 덮지 않도록 부여한다.

## 배운 점

회복 화면은 계산 시점에 읽은 기록으로 근거를 연결하고, 볼륨 화면은 선택 기간의 완료 세트로 합계를 표시한다. 같은 운동이 두 화면에 나와도 표시 값의 단위와 근거는 각각 확인할 수 있어야 한다. 보관 원본과 로컬 연결에 공통 식별자가 있으면 한 경로만 집계한다.

## 기능 공지 후보

‘근육 지도에서 운동 원본 세트 보기’를 공지 후보로 등록한다. Activity → 근육 지도 → 부위 선택 → 실제 훈련 볼륨의 운동을 열면 완료한 세트의 유형, 중량과 반복을 확인할 수 있다. 공지 대상 빌드는 미정이다. [A03 실제 앱 화면](../../design/phone-design-map/actual/a03-muscle-recovery-volume-2026-12-16/index.html)
