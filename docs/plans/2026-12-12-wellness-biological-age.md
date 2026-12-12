---
topic: wellness-biological-age
date: 2026-12-12
status: implemented
confidence: high for record coverage, low for numerical estimates with current inputs
related_solutions:
  - docs/solutions/healthkit/2026-12-05-wellness-sleep-source-intervals.md
  - docs/solutions/testing/2026-12-12-recent-screen-visual-contracts.md
related_brainstorms: []
---

# 웰니스 생물학적 나이와 기록 범위

## 배경

강조를 반영한 시안의 웨어러블 추정, 수집 상태, 미래 혈액검사 상세를 검토했다. H01의 측정 기록 바로 아래에서 웰니스 상세로 들어간다. 생물학적 나이의 숫자와 주간 추세는 제품에서 검증 가능한 모델로만 제공한다. HTML의 합성값은 화면 흐름 설명에 사용했다.

2026-12-12 확인한 기준 브랜치는 `0b66cc46cccb449c67b85290fcd5b6a0c5823fa5`다. `docs/plans/`, `docs/brainstorms/`, `todos/`에서 직접 관련 선행 항목은 찾지 못했다. 두 관련 해결책의 수면 채택 구간과 최신 화면의 접근성 기준을 따른다.

## 요구사항

- 웰니스 내부의 가벼운 행, 네이티브 뒤로 가기, 읽을 수 있는 기록 범위를 제공한다.
- 최근 완료한 28일의 기록이 있는 날짜를 주별로 배치한다. 28일은 표시 범위이며 계산 가능 여부를 뜻하지 않는다.
- Apple 건강에서 조회한 수면, 안정시 심박수, 걸음 수와 최대 산소 섭취량의 기록 일수를 표시한다. 개별 지표는 측정 내역과 사용 가능한 출처를 보여준다.
- 기간 내 기록 없음, 조회 실패, 기록 조회 중을 구분한다. HealthKit에서 빈 읽기 결과만으로 읽기 권한을 거부했다고 판단할 수 없다.
- 수면과 심박수의 채택 출처와 측정 시각은 기존 바이탈 출처 경로를 재사용한다. 걸음 수는 Apple 건강 일별 집계 경로를 표시한다.
- 기존 권한, 기기 로컬 처리, HealthKit 샘플 정책을 재사용한다. 계정, Clinical Records 권한, 업로드, 외부 처리, 새 동기화 경로가 필요한 경우 후속 범위로 검토한다.
- 사용자가 기록 범위와 출처를 먼저 출시하고 나이 숫자는 모델 검증 후 추가하는 범위를 선택했다.

## 근거와 대안

| 후보 | 확인된 조건 | 구현 판단 |
|---|---|---|
| [Bevel 방법](https://www.bevel.health/blog/biological-age-the-basics) | 수면·활동·체력·생활습관·선택적 혈액 자료를 사용한다. 결합 계수와 누락 처리 방식은 제품 구현에 필요한 수준으로 공개되지 않았다. | 방법을 복원하거나 공개된 신뢰도 임계값을 DUNE에 적용하지 않는다. |
| [Apple Health Age](https://www.apple.com/newsroom/2026/09/apple-advances-health-and-fitness-capabilities-using-apple-intelligence/) | 건강 앱에서 제공한다. [HealthKit 공개 자료형](https://developer.apple.com/documentation/healthkit/data-types)과 iOS 27.2 SDK HealthKit 헤더에서 읽을 수 있는 점수 자료형은 발견되지 않았다. | 현재 SDK에서 점수를 가져오는 제품 경로가 없다. |
| [PpgAge](https://www.nature.com/articles/s41467-025-64275-4) · [CosinorAge](https://cosinorage.readthedocs.io/en/latest/theoretical_background.html) | 각각 Apple Watch PPG 구간과 분 단위 ENMO 가속도 자료가 입력이다. | 현재 DUNE의 일별 집계를 대신 입력할 수 없다. |
| [MoveIt! Age](https://pmc.ncbi.nlm.nih.gov/articles/PMC12972362/#sec27) | 착용시간을 검증한 걸음 수, 만 나이로 학습했다. 연구의 한계에 주간 변화 추적의 검증 공백이 명시돼 있으며 상업적 사용에는 별도 허가가 필요하다. | HealthKit 일별 집계만으로 착용 품질과 주간 타당성을 입증할 수 없다. |
| [PhenoAge](https://journals.plos.org/plosmedicine/article?id=10.1371%2Fjournal.pmed.1002718) | 검사 9개 항목, 채혈일 기준 만 나이, 논문의 단위와 변환을 사용한다. 현재 DUNE에는 의료 문서나 검사 패널 연동이 없다. | 독립된 미래 상태로 유지한다. |
| DUNE 기록 범위 | 현재 조회 경로로 실제 관측일과 공백을 표시할 수 있다. | 네이티브 상세와 검증을 준비한다. 출시와 나이 산출은 별도 단계다. |

수면·안정시 심박수·걸음 수의 관측 일수는 근거로 검증할 수 있다. 모델 선택은 동일 입력, 대상 인구, 웨어러블 장치와 결측, 외부 검증, 반복 측정의 해석 및 사용 권한을 확인한 뒤 진행한다.

## 영향 파일과 구현 단계

| 단계 | 파일과 변경 | 확인 |
|---|---|---|
| 1. 배치 | `docs/design/layout-map/`, `docs/design/phone-design-map/screen-inventory.md` | H01에 진입 행을 반영하고 상세 화면 ID·기기 배치·큰 글씨 기준 등록 |
| 2. 기록 범위 | `DUNE/Domain/Models/WellnessRecordCoverage.swift`, 기존 HealthKit 조회, `DUNETests/WellnessRecordCoverageTests.swift` | 서로 다른 날짜 중복 제거, 창 밖 입력 제외, DST, 없는 값과 조회 실패 구분 |
| 3. 상세 화면 | `DUNE/Presentation/Wellness/WellnessView.swift`, `WellnessRecordCoverageView.swift`, Shared 문자열 카탈로그 | 기록 분포 강조, 항목별 실제 기록, 네이티브 push, 접근성 일수와 날짜, 한국어·영어·일본어 |
| 4. 검증 및 실제 맵 | `DUNEUITests/Full/WellnessRecordCoverageUITests.swift`, 실제 디자인맵 | iPhone·iPad·Duo의 영향 상태에서 표시 및 복귀 검증, 캡처 출처 등록 |

## 경계 조건

- 달력 기준 어제를 마지막 날로 사용한다. 당일의 부분 집계는 다음 날 범위에 들어온다. 1일은 날짜 전환 기준이며 86,400초 고정 간격을 사용하지 않는다.
- 동일 날짜의 복수 표본은 한 칸이다. 성공한 조회의 빈 목록은 받은 기록 없음으로 표시한다. 한 지표의 조회 실패는 다른 지표의 표시를 막지 않는다.
- 다른 화면이 기록을 수정한 후 돌아오는 경우 새로고침에서 최신 범위를 읽는다. 취소된 읽기 결과는 현재 화면을 덮지 않는다.
- 수면은 기존 wake-day 규칙과 채택 출처를 유지한다. 걸음 수와 VO₂ max에 있는 날짜는 각각 원본 조회 규칙에 맞춰 포함한다.

## 검증 전략

- `python3 scripts/plan-ui-tests.py --base main`으로 현재 영향 경로와 필요 플랫폼을 확인한다.
- 표준 실행기로 `WellnessRecordCoverageTests`와 새 Wellness UI selector만 우선 실행한다. 화면에서 데이터 있음/적음/부분 실패, 지표 상세 진입, 뒤로 가기와 선택 유지 확인.
- iPhone·iPad·Duo 외부 및 내부의 H01 진입 행과 상세를 합성 데이터로 새로 캡처한다. 사용자 화면·포커스와 다른 작업의 기기는 보존한다.
- Xcode 설정 검증, 문자열 포맷 및 추출 상태 검사는 기존 규칙을 따른다. Watch에는 새 데이터 소비자가 없다.

## 위험과 확신

| 위험 | 처리 |
|---|---|
| 기록이 많다는 이유만으로 나이 산출이 가능하다고 오인 | 표시 범위와 값 산출 자격을 분리하고 현재는 기록 상태만 보여준다. |
| 앱 데이터에서의 반복측정에 적합하지 않은 나이 표시 | 모델 경계 충족과 검증 없이는 제품 결과를 표시하지 않는다. |
| 검사 기록 혼합 | 채혈일 기준 나이와 단위 검증을 독립 경로로 다룬다. |
| HealthKit 실패가 빈 기록처럼 표시 | 항목별 실패 상태 제공 및 명시적 새로고침. |

기록 범위는 기존 읽기 경로와 재사용 근거가 있어 확신이 높다. 배포 가능한 주간 나이 수치 추정은 입력·모델 적용성에 관한 추가 증거가 필요하다.

## 구현 검증

단위 테스트 3건과 iPhone·iPad·Duo 접힘·펼침 화면 테스트 8건이 통과했다. [실제 캡처 16장](../design/phone-design-map/actual/wellness-record-coverage-2026-12-12/index.html)을 통합 실제 화면 디자인맵에 등록했다.
