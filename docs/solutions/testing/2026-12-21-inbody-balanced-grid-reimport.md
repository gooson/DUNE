---
tags: [inbody, reimport, body-composition, swiftdata, duplicate, assessment, wellness, ui-testing]
category: testing
date: 2026-12-21
severity: important
related_files:
  - DUNE/Data/Persistence/InBodyImportStore.swift
  - DUNE/Presentation/Wellness/Components/WellnessBodySummaryCard.swift
  - DUNETests/InBodyImportStoreTests.swift
  - DUNEUITests/InBodyImportUITests.swift
related_solutions:
  - docs/solutions/testing/2026-12-21-inbody-report-assessments.md
---

# 기존 인바디 기록의 누락 판정 보완

## Problem

초기 OCR 버전으로 저장된 결과에는 수치가 있으나 BMI, 체지방률, 부위별 근육·지방 판정이 비어 있을 수 있다. 동일 결과지를 다시 가져오더라도 기존 검사 시각의 상세 기록이 발견되면 중복 처리로 건너뛰던 저장 경로에서는 개선된 인식 결과를 반영할 수 없었다. 웰니스 신체 변화 카드도 추세가 있는 셀과 없는 셀의 높이가 달라 항목 정렬 및 입력 경로를 읽기 어려웠다.

## Solution

검토 화면과 저장 경로에서 동일한 `reviewStatus`를 사용한다. 기존 검사와 새 검사의 측정 분, 유효성, 식별 수치, 공유 숫자, 성별과 기기 모델을 비교한다. 주요 수치 세 개 이상이 일치하거나, 동일한 두 개의 주요 수치만 보유한 축약 기록이 일치하는 경우를 식별 가능으로 판단한다. 고유한 기존 상세 및 연결된 신체 기록이 확인되고 양쪽이 과거 이력 요약이 아닐 때에 한해 누락 판정을 채운다.

원래 payload에서 비어 있는 BMI, 체지방률, 다섯 부위의 근육과 지방 판정만 선택한다. 상세 ID, 모든 기존 수치와 판정, 연결, 출처, 소유권과 HealthKit 동기화 상태를 보존한다. 전용 보완 작업은 HealthKit에 쓸 샘플을 만들지 않는다. 업데이트 수는 새 기록 수와 별도로 집계하고 중복 가져오기에도 기존 상세 하나를 유지한다.

웰니스 카드는 공통 그리드 행의 상단과 높이를 맞추고 최근 인바디, 입력 선택지, 짧은 저장·보완 결과를 함께 표시한다. 대형 글자 환경에서는 공간에 따라 레이아웃을 조정한다.

## Prevention

- 저장 조건과 검토 안내는 동일한 판정 함수를 사용한다. 날짜만으로 상세 기록을 식별하지 않으며 불확실한 연결이나 충돌은 건너뛴다.
- 동일 사진의 재가져오기, 이미 존재하는 판정, 일부만 누락된 판정, 공유 수치 불일치, 유효하지 않은 연결, 여러 번 가져오기와 HealthKit 상태 보존을 단위 검증한다.
- 합성 결과지로 최초 저장 → 같은 결과 재가져오기 → 보완 안내 → 저장 → 통합 기록 상세의 실제 수정 판정을 확인하는 UI 검증을 둔다.
- 신체 카드의 정렬과 각 행의 이동 동작을 전용 UI 검증에 포함한다.

## Lessons Learned

OCR 개선을 기존 저장분에 적용할 때는 중복 가져오기와 안전한 부분 갱신을 구분해야 한다. 동일 검사라고 판단할 수 있는 증거가 있는 경우 기존 데이터의 의미와 연결을 유지하면서 인식이 개선된 필드를 보완할 수 있다. UI 검증에서는 최초 저장과 재가져오기를 한 실행에서 연결하되 결과 수, 원래 수치, 실제 판정까지 확인해야 저장 경로 전체를 검증할 수 있다.

## Verification

- iOS 앱 빌드 성공 및 `InBodyImportStoreTests` 6개 통과. 4개 동기화 상태와 7개 충돌 입력을 포함한다.
- `InBodyImportUITests` 네 경로 통과. 같은 결과 재가져오기에서 기존 70.2 kg과 하나의 상세 기록을 유지하며 근육·지방 판정이 채워졌다.
- 최초 시뮬레이터 검증에서 입력 버튼 행이 세로였기 때문에 두 버튼을 같은 높이·너비로 조정했다. 변경 후 그리드와 입력 버튼의 실제 이동, 저장된 결과 재가져오기를 다시 확인했다.
- [실제 화면과 소스·테스트 증거](../../design/phone-design-map/actual/inbody-balanced-grid-2026-12-21/evidence.json).
