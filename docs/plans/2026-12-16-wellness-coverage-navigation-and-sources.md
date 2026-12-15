---
tags: [wellness, healthkit, coverage, provenance]
date: 2026-12-16
category: plan
status: implemented
---

# 웰니스 28일 기록 범위와 측정 출처

[승인 시안과 화면 계약](../design/layout-map/wellness-record-coverage-proposal.md) · [실제 앱 전후 화면](../design/phone-design-map/actual/wellness-coverage-provenance-2026-12-16/index.html)

## 목표

H01 측정 기록에서 기록 범위를 직접 연다. 신체 나이 Beta에는 추정 나이와 만 나이, 필요한 대기 상태를 표시하고 계산 기간과 사용 지표는 기존 상세에서 유지한다. H15에서 지표와 날짜를 선택해 H16의 동일 집계와 출처로 이동한다. 비어 있는 결과, 확인된 이력 경계, 확인 중, 조회 실패를 구분한다.

## 관련 자료

- 28일 창과 출처 표기 규칙은 [기존 기록 범위 구현](../solutions/general/2026-12-12-wellness-record-coverage.md)을 재사용한다.
- 수면 기상일 및 채택 구간은 [수면 출처 구간 처리](../solutions/healthkit/2026-12-05-wellness-sleep-source-intervals.md)를 따른다.
- HealthKit이 명시적으로 돌려준 제한 경계만 표시한다. 시작 경계를 확인할 수 없을 때는 권한 상태를 추정하지 않는다. [Apple HealthKit 권한 문서](https://developer.apple.com/documentation/healthkit/authorizing-access-to-health-data)

## 영향 파일

| 경로 | 변경 |
| --- | --- |
| `DUNE/Presentation/Wellness/WellnessView.swift`, `WellnessVitalSourceViews.swift` | 측정 기록에 직접 탐색 경로를 넣고 기존 Beta 링크를 유지한다. |
| `DUNE/Presentation/Wellness/WellnessRecordCoverageView.swift` | 진입 위치, 날짜 표, 선택일 상세 및 조회 상태와 Beta 요약을 표시한다. |
| `DUNE/Domain/Models/WellnessRecordCoverage.swift`, `DUNE/Data/HealthKit/WellnessRecordCoverageLoader.swift` | 확인된 경계, 성공 조회 시각, 안정적인 날짜 선택과 출처 데이터를 전달한다. |
| `Shared/Resources/Localizable.xcstrings` | en 원본 및 한·일 번역 키와 포맷을 검증한다. |
| `DUNETests/WellnessRecordCoverageTests.swift`, `DUNEUITests/Full/WellnessRecordCoverageUITests.swift` | 날짜 경계·출처·독립 진입과 복귀를 합성 기록으로 검증한다. |
| `docs/design/layout-map/`, `docs/design/phone-design-map/actual/` | 시안과 합성 자료 네이티브 캡처를 연결한다. |

## 구현 순서

1. 측정 기록에 단일 탐색 행을 넣는다. 진입 시 Beta 없이 기록 범위를 열고 Beta를 누르면 기존 계산 상세로 이어진다. 계산 방식과 건강 권한 요청 범위는 유지한다.
2. 기존 캘린더와 지표별 조회를 유지한다. 유형별 확인된 날짜를 기록하고 잘린 수면·일별 걸음 합계는 보류한다. 경계 시각과 그 이후의 검증된 샘플을 표시한다.
3. H15의 날짜 선택, 집계와 동일한 H16 기록·출처 경로, 기록 목록 대체 경로를 연결한다. 값, 기상일·측정일·집계일, 수신과 조회 성공 시각을 서로 다른 레이블로 표시한다. 앱이 확인하지 못한 기기나 시간을 만들지 않는다.
4. 화면 흐름, 현지 날짜·자정·기간 경계, 일부 실패 및 조회 중 전환을 검증한다. H01·H15·H16과 출처의 변경 상태를 실제 캡처로 등록한다. 앱 공지 후보는 웰니스의 새 독립 진입이며 공개 공지는 실제 캡처와 함께 별도로 판단한다.

## 테스트 전략과 위험

- `WellnessRecordCoverageTests`와 `HealthDataAccessWindowTests`에서 날짜의 양끝과 유형별 경계를 확인한다. 기상일, 하루 중간 제한, 실패와 정상 빈 결과, 경계를 확인할 수 없는 상태를 포함한다.
- `WellnessRecordCoverageUITests`의 직접 진입·날짜 선택·출처·복귀·실패·Beta 정상/미수집 selector를 리뷰 후 확정한다. 폰에서 흐름을 먼저 확인하고, iPad 및 Duo 접힘·펼침에는 영향받은 화면을 순차 검증한다. Watch 자체 화면이나 건강 모델 산식은 변경 대상이 아니다.
- 백그라운드에서 이력 경계가 바뀔 때 이전 해석이 노출되지 않도록 새 세션 조회 전 기존 값을 비우고 오래된 응답을 폐기한다. 일반 조회가 진행 중일 때는 이미 확인된 범위 안의 성공값만 유지한다.
- 지역 달력으로 하루 경계를 계산한다. 데이터가 없는 날은 0 또는 권한 거부로 표시하지 않는다. 걸음 수는 Apple 건강 일별 집계로 표시한다.
- Xcode 자동 문자열 추출, 한국어 날짜/단위, 큰 글씨, 새 UI ID와 실제 캡처가 완료 검증에 포함된다.

## 검증 결과

- iOS 빌드와 단위 테스트 30개가 통과했다. iPhone에서 전체 대상 클래스 7개, 자정이 아닌 VO₂ max 보정 뒤 iPhone 1개, iPad 2개, Duo 접힘·펼침 2개씩 통과했다. 캡처는 영어 앱 UI와 합성 기록을 사용했다. 한·일 번역은 문자열 카탈로그를 검사했으며 실기기 HealthKit 설정과 Mac 미러는 이번 화면 실행에 포함되지 않았다.
- 기본 글씨의 앱 내비게이션과 배치를 확인했다. 큰 글씨 경로의 날짜 메뉴와 선택 상태는 코드 검토에 포함했다. [기기·상태별 실제 화면](../design/phone-design-map/actual/wellness-coverage-provenance-2026-12-16/index.html)
