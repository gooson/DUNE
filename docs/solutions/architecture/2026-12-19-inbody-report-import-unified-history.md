---
tags: [swiftdata, healthkit, vision, inbody, body-composition, multilingual-ocr, backup]
category: architecture
date: 2026-12-19
severity: important
related_files: [DUNE/Data/Persistence/InBodyImportStore.swift, DUNE/Data/Persistence/Models/InBodyMeasurementRecord.swift, DUNE/Data/Services/InBodyReportParser.swift, DUNE/Data/Services/InBodyReportRecognizer.swift, DUNE/Data/HealthKit/InBodyUnifiedBodyHistory.swift, DUNE/Presentation/BodyComposition/InBodyReportDetailView.swift]
related_solutions: [2026-03-08-wellness-body-record-healthkit-sync-lifecycle.md]
---

# 인바디 결과지와 통합 신체 기록

## Problem

기존 신체 기록과 HealthKit은 결과지의 골격근량, 인바디 점수, 부위별 평가 등 전문 분석 데이터를 모두 보존할 수 없다. 특히 기존 `BodyCompositionRecord.muscleMass`는 제지방량으로 HealthKit과 동기화되므로 골격근량을 이 필드에 넣으면 기존 기록의 의미가 달라진다. 결과지에는 측정 시각이 다른 과거 기록도 포함될 수 있고 문서 언어는 앱 언어와 다를 수 있다.

## Solution

| 변경 | 역할 |
|---|---|
| `InBodyMeasurement` | 문서 언어와 독립적인 단위, 구조화된 수치와 판정, 범위 검증 |
| `InBodyReportRecognizer`, `InBodyReportParser` | 온디바이스 Vision OCR, PDF 텍스트 및 페이지 영상, 다국어 별칭과 불확실한 측정값 표시 |
| `InBodyMeasurementRecord`, V22, `AppOwnedBackup` | 기존 body record ID와 연결한 별도 데이터, CloudKit 호환 기본값과 백업 복구 |
| `InBodyImportStore`, `BodyCompositionWriteService` | 원자적 로컬 저장, 동일 시각 중복 확인, 선택적 HealthKit 쓰기와 재시도 |
| `InBodyUnifiedBodyHistory` | 체중·체지방률·제지방량·BMI의 통합 조회 |
| `InBodyReportDetailView` | 기존 A03 앞뒤 근육 경로를 다섯 측정 부위로 묶어서 판정과 추이 표시 |

저장 단계는 먼저 검토를 마친 측정값과 연결된 body record를 SwiftData transaction으로 보존한다. HealthKit은 선택과 권한에 따라 지원 가능한 데이터만 기록한다. 부분 실패 또는 권한 거부 상태에서도 로컬 결과를 열 수 있으며, 상세에서 동기화를 재시도할 수 있다. 기존 수동 기록이 같은 시각에 있다면 일치하는 값과 빈 항목만 결합한다. 삭제 시 이미 있던 수동 기록은 보존하고 해당 인바디 결과가 소유한 HealthKit 샘플만 정리한다.

과거 행은 검사 일시, 체중, 골격근량, 체지방률을 모두 확인할 수 있는 경우에 가져온다. 원본 결과지와 회원번호는 저장하지 않는다. 여러 개의 현재 측정 결과가 한 번에 인식되면 한 건씩 가져오도록 안내한다.

## Prevention

- [ ] 기존 HealthKit quantity 의미와 새 전문 분석값의 의미가 일치하는지 확인한다.
- [ ] 이전 SwiftData 모델 체크섬, 백업/복구의 연결 ID, 동기화 부분 실패를 검사한다.
- [ ] 문서 언어와 앱 표시 언어를 독립적으로 처리하고 불확실한 숫자는 사용자 확인을 통과해야 저장한다.
- [ ] 스캔·저장 작업 중 중복 입력과 시트 닫기를 막고 로컬 저장 이후의 HealthKit 실패를 사용자에게 표시한다.
- [ ] 기존 근육 맵의 좌우를 검사 대상 기준으로 구분하고 낮음·표준·높음의 색과 텍스트를 확인한다.

## Lessons Learned

그래프 눈금 또는 두 열의 숫자가 OCR의 후보가 될 수 있다. 실제 한국어 결과지로 온디바이스 파서를 점검했고, 읽히지 않는 항목과 일시가 불완전한 과거 기록은 수동 검토 경로로 남겼다. 다양한 장비·서식과 실기기 카메라 및 HealthKit 사용에는 별도의 검증이 필요하다. 외부 HealthKit 샘플의 기존 일별 이력 그룹에는 여러 시각이 섞일 수 있으며 차트는 샘플 단위로 중복을 제거한다.

## 실제 화면과 새 소식 공지 후보

사용자에게 보이는 기능이므로 새 소식 공지 대상이다. 대상 앱 버전이 확정되면 등록한다.

- 제목: 인바디 결과지 가져오기
- 요약: 사진이나 PDF에서 인바디 수치를 확인하고 신체 기록에 저장하세요. 근육량, 체지방 변화와 각 부위 평가를 하나의 기록에서 확인할 수 있어요.
- 시작 경로: Wellness → + → Import InBody Results
- 지원 기기: iPhone, iPad, iPhone Duo. 카메라 스캔은 기기가 지원할 때 제공하며 PDF·사진·직접 입력을 선택할 수 있다. Health 앱 저장은 선택과 쓰기 권한에 따라 달라진다.
- 실제 화면: [입력부터 상세까지](../../design/phone-design-map/actual/inbody-report-import-2026-12-19/index.html)
- 공지 캡션: 결과지 가져오기 방법을 선택하세요. 측정값과 날짜를 확인하세요. 신체 기록을 열어 부위별 평가를 확인하세요.
