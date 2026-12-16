---
topic: A03 근육 회복과 실제 훈련 볼륨
date: 2026-12-16
status: implemented
confidence: medium
related_solutions: [2026-09-26-fatigue-volume-double-counting.md, 2026-02-27-muscle-map-volume-mode-integration.md, 2026-12-16-training-readiness-factor-evidence.md]
related_brainstorms: [2026-02-27-muscle-map-detail-view.md]
---

# A03 근육 회복과 실제 훈련 볼륨 구현 계획

## 배경과 요구사항

승인된 iPhone 시안의 근육 지도 → 회복 추정 근거와 실제 볼륨 → 원본 운동 세트를 기존 Activity A03 경로 안에 연결한다. 좁은 폭에는 회복·지도·볼륨을 세로로 배치하고 넓은 폭에는 지도와 기록을 나란히 둔다. 지도 또는 텍스트 메뉴에서 근육을 선택한다. 원본 운동 상세에서 복귀하면 근육, 지도 모드, 기간과 스크롤 문맥을 유지한다. 기존 테마, 회복 계산, 전면·후면 SVG와 환산 세트 모드, 전체 근육 분석을 재사용한다.

## 접근 방식

기존 Activity 입력을 읽기 전용으로 연결한다. 회복 근거에는 해당 계산이 읽은 운동의 안정적 식별자와 갱신 시각을 전달한다. 실제 볼륨은 선택한 부위가 주동근 또는 보조근인 운동의 완료 세트에서 계산한다. HealthKit과 로컬 연결 운동은 중복 계상하지 않는다. 로컬 세트나 이미 저장된 DUNE 보관 세트가 있는 운동만 중량을 집계한다. 운동 부하 추정치나 보조근 환산 세트를 원본 세트로 사용하지 않는다.

| 대안 | 비교 | 선택 |
| --- | --- | --- |
| 기존 주간 환산 합계를 재사용 | 적은 연결 작업, 실제 중량과 원본 추적 불가 | 제외 |
| A03에서 별도 피로 모델 실행 | 링크를 만들 수 있지만 기존 모델과 시간이 어긋남 | 제외 |
| 같은 계산에서 출처 식별자를 전달하고 실제 기록 집계 분리 | 기존 결과를 유지하며 원본을 추적 | 채택 |

## 영향 파일

| 영역 | 경로 | 역할 |
| --- | --- | --- |
| Activity 입력과 계산 | `DUNE/Presentation/Activity/ActivityViewModel.swift`, `DUNE/Domain/Models/{ExerciseRecordSnapshot,CompoundFatigueScore}.swift`, `DUNE/Domain/UseCases/FatigueCalculationService.swift` | 계산과 원본 ID 연결, 가용성 전달 |
| 화면과 집계 | `DUNE/Presentation/Activity/ActivityView.swift`, `DUNE/Presentation/Activity/MuscleMap/`, `DUNE/Presentation/Activity/Components/MuscleRecoveryMapView.swift` | 지도 선택, 테마, 볼륨 기간 및 운동 상세, 날짜 버킷 |
| 현지화 | `Shared/Resources/Localizable.xcstrings` | 영어·한국어·일본어 |
| 검증 | `DUNETests/`, `DUNEUITests/Full/`, 관련 합성 시드 | 기간과 누락 처리, 탐색과 원본 표현 |
| 디자인 | `docs/design/layout-map/activity-muscle-map-detail-a03.html`, `docs/design/phone-design-map/actual/` | 배치 계약, 변화한 A03와 원본 세트의 실제 캡처 |

## 구현 순서

1. 날짜, 원본 기록 식별자, 저장된 세트 형태와 읽을 수 있는 자료를 묶는다. 피로 입력에는 출처 ID만 추가하고 기존 점수에는 손대지 않는다. 집계의 완료 여부와 유형, 중량 없는 운동의 횟수, 출처별 중복을 테스트한다.
2. A03의 근육 표시와 텍스트 메뉴, 선택 근육의 피로 및 실제 기록을 연결한다. 현재 A03의 전체 근육 목표·분포와 정보 흐름은 이어서 열 수 있게 유지한다. 운동 행을 누르면 읽기 전용 상세로 push한다.
3. 번역과 접근성 식별자를 추가한다. 합성 레그 프레스 80 kg × 10, 10, 9회의 합계 2,320 kg, 기간 이동 및 뒤로 가기, 원본 없는 운동 및 기록 없음을 검증한다.
4. 전용 iPhone·iPad·Duo 외부·내부 화면에서 필요한 selector를 실행하고 해당 상태 PNG를 같은 실제 디자인맵에 추가한다. Watch의 A03 소비 경로는 없다. 새 소식 공지 후보와 화면 경로를 해법 문서에 남긴다.

## 상태 계약과 엣지 케이스

| 상태 | 처리 |
| --- | --- |
| 기간 | 오늘을 포함한 달력일 7·14·28일. 기준 시각보다 미래에 있는 기록은 집계하지 않는다. |
| 완료와 미완료 | 완료한 워밍업·드롭·실패 유형 및 완료 세트만 합산한다. 원본 상세에서는 미완료를 별도로 표시할 수 있다. |
| 맨몸·중량 정보 없음 | 유효한 횟수와 세트 수를 표시한다. 체중 재환산이나 0 kg 채움을 피한다. |
| 복합 운동 | 같은 근육 안에서 한 번만 합산한다. 해당 운동의 전체 기록이 여러 부위에 표시될 수 있음을 안내한다. |
| 근육 매핑 없음 | 부위별 총합에서 제외하고 그 이유와 조회 가능한 출처를 전달한다. |
| 원본 세트 없음·조회 실패 | 운동 메타데이터와 추정 기여는 표시 가능하다. 0세트는 확인 가능한 기간의 완료 기록이 없을 때만 표시한다. |
| 뒤로 이동 | 동일 근육·기간·모드에 복귀한다. |

## 검증 전략과 리스크

- `scripts/plan-ui-tests.py --base main` 결과와 호출부를 대조한다. 관련 `MuscleMapEvidenceTests`, 피로 계산 및 기존 A03 모델 단위 테스트와 새 A03 경로 UI selector를 우선한다. Watch에 화면이 없고 새 표시 모델은 iOS 전용이다. 피로 계산 소비자가 있는 플랫폼은 공유 변경 영향을 확인한다.
- 앱/유닛/UI/캡처는 한 번에 하나씩 실행한다. 표준 실행기의 기본 jobs 2, 인덱스 및 병렬 테스트 OFF를 유지한다. build 900초, unit/UI 1200초 시작 예산을 적용한다. 새 기기에서 필요한 핵심 상태만 실행한다.
- 날짜 경계와 서머타임은 Calendar를 사용한다. 원본 출처가 없으면 기존 추정 근거는 읽을 수 있도록 제공한다. 최근 HealthKit 자료가 일부이거나 권한상 관측 범위를 확정할 수 없으면 실제 집계와 기록 가용성을 구분한다.
- A03 좁은 화면과 큰 글씨에서 내용이 스크롤로 도달하는지, 고른 부위를 색 외의 표시로 알 수 있는지, 테마가 원본 화면까지 이어지는지 확인한다.
- 빌드 전후에 `swift scripts/format-xcstrings.swift --check --check-manual`을 실행한다. 테스트와 갤러리 PNG에는 개인 기록을 사용하지 않는다.

## 신뢰도

회복 계산과 세트 집계의 단위 테스트, iPhone·iPad·Duo 접힘·펼침의 앱 실행에서 구현을 확인했다. [실제 앱 캡처](../design/phone-design-map/actual/a03-muscle-recovery-volume-2026-12-16/index.html)
