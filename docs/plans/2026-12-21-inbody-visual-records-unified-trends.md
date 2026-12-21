---
topic: InBody visual detail and source-aware body history
date: 2026-12-21
status: completed
related_solutions:
  - docs/solutions/architecture/2026-12-19-inbody-report-import-unified-history.md
  - docs/solutions/testing/2026-12-21-inbody-csv-import-and-localization.md
  - docs/solutions/testing/2026-12-21-inbody-balanced-grid-reimport.md
---

# 인바디 상세·신체 기록·통합 지표 추이 개선

## 요구사항

- 사용자가 승인한 Astra H21 인바디 결과와 H06 신체 기록 시안을 실제 SwiftUI에 적용한다. H21은 점수·체성분·부위별 지도·체중 조절·임피던스·운동별 열량·수분·출처, H06은 실제 검사 및 측정 이벤트와 지표별 변화, 출처와 기간, 지표 상세를 포함한다.
- CSV·사진·PDF·직접입력으로 저장된 모형의 모든 인바디 기록을 해당 지표별 추이에 포함한다. BMI, 체중, 체지방률, 제지방량과 인바디 전용 지표를 구분한다.
- HealthKit에서 가져온 개별 측정 일시와 출처를 보존하고 DUNE이 동기화한 샘플 또는 일치하는 외부 샘플을 중복 표시하지 않는다. 동일 날짜의 서로 다른 검사와 다른 값은 각각 보존한다. 건강 앱 쓰기도 동일 식별자와 기존 수치 확인으로 중복을 방지한다. 읽기 실패는 외부 기록의 부재로 해석하지 않는다.
- 사용자 승인 시안은 `docs/design/layout-map/`에 보존하고 해당 실제 화면 디자인맵을 새 캡처로 업데이트한다.

## 구현 계획 및 영향 파일

1. `BodyCompositionQueryService`, `BodyCompositionViewModel`, `InBodyUnifiedBodyHistory`, `InBodyLocalHistorySnapshot`: HealthKit UUID/source/date, app-owned sync ID, local manual/report identity와 matching policy, BMI, full metric history and card sparkline/comparison parity. 전용 측정 지표 모델은 기존 파일/모델에 연결한다.
2. `BodyHistoryDetailView`, `WellnessView`: H06 실제 이벤트/지표 전환, 날짜 및 출처 필터, 119건 전체 보고서 목록, 기존 편집·삭제·상세 진입 경로 및 측정 단위 보존. 지표별 상세 차트와 원본 측정 행에 같은 통합 데이터 사용.
3. `InBodyReportDetailView`: H21 시안의 시각화 구현. 실제 범위와 판정이 있을 때만 표준 표시, 지역 등급 색과 숫자 구분, 미확인 균형 코드 해석 금지, 기존 근육맵 경로 사용, 접근성·큰 글자 상태 유지.
4. `BodyCompositionWriteService`와 `InBodyImportStore`의 실제 쓰기 경로: 정확한 동일 HealthKit 샘플 재사용, 동일 DUNE sync identifier 갱신, 다른 값·시각 및 권한 오류 안전 처리. 외부 출처 기록 삭제 금지.
5. `DUNETests` 및 `DUNEUITests`: 119개의 합성 보고서·혼합 날짜와 출처·중복·BMI·전용 지표·한국어 다크/라이트 실제 탐색, 차트 조회, H21 전환·기록 출처·입력 보존. 실기기 iPad는 개인 데이터나 설정을 초기화하지 않는 read-only 검증 및 필요 시 완전 격리된 합성 인메모리 검증으로 수행한다. 건강 앱의 실제 읽기 및 synthetic write 증거를 구분한다.

## 위험과 검증 범위

통합 조회에서는 동일 날짜의 서로 다른 실제 측정 일시와 값을 보존한다. 이전에 승인된 CSV 가져오기 정책에 따라 하루에 기존 인바디 결과와 CSV 측정이 각각 한 건이면 날짜 단위 갱신을 유지한다. 같은 날짜에 여러 검사 시각이 포함된 CSV는 각 검사 시각을 구분한다. HealthKit의 시간과 값 일치 시 로컬 보고서/수동 기록과 통합하고 출처 연결 근거를 유지한다. 보호된 건강 앱 샘플이나 개인 데이터는 변경하지 않는다. 기존 단위·샘플 동기화 동작과 보고서 ID·연결·삭제 정책을 유지한다. 동기화 상태, 빈/일부 누락, 높은 데이터량, iPad와 iPhone의 카드/탭/차트 배치를 검증한다. 동일한 검증은 재실행하지 않으며 사용자가 승인한 전용 시뮬레이터와 연결된 물리 iPad Pro M4만 사용한다.

## 구현 및 검증 결과

실기기 iPad의 실제 저장소 탐색과 합성 119건 검증, 인바디 상세·개별 측정 화면을 통과했다. 전용 시뮬레이터에서 H06·H21–H24 진입과 상호작용을 확인했으며 지표별 통합·중복·가져오기 단위 테스트 38건이 통과했다. 최종 실제 화면과 출처는 [캡처 증거](../design/phone-design-map/actual/inbody-visual-history-2026-12-21/evidence.json)에 기록했다.
