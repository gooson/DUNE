---
topic: InBody report import and unified body records
date: 2026-12-19
status: implemented
confidence: medium
related_solutions:
  - docs/solutions/architecture/2026-03-08-wellness-body-record-healthkit-sync-lifecycle.md
  - docs/solutions/security/2026-02-15-input-validation-swiftdata.md
  - docs/solutions/architecture/2026-03-29-migration-dead-code-cleanup.md
related_brainstorms: []
---

# 인바디 결과지 가져오기와 통합 신체 기록

## Context

[승인 시안](../design/layout-map/inbody-report-import-proposal.html)의 사진·PDF 입력, 측정값 검토, 상세 조회, 기존 A03 근육맵을 구현한다. 기존 `BodyCompositionRecord`의 `muscleMass`는 HealthKit 제지방량으로 연결되며 인바디 골격근량을 여기에 쓰면 안 된다. 기존 스키마 체크섬과 수동 기록을 보존한다.

## Requirements

- 사진 보관함, 문서 스캔, PDF 가져오기, 직접 입력에서 검사 결과를 기기에서 인식한다. 앱 언어와 문서 언어를 독립적으로 처리하며 Vision 지원 언어 및 다국어 필드 별칭을 사용한다. 인식이 불확실한 값이나 누락 값은 사용자가 확인·수정한다.
- 검사 시각과 기존 공통 신체 필드를 `BodyCompositionRecord`로 연결하고 별도 `InBodyMeasurementRecord`에 원본의 추가 수치·판정·범위·출처·동기화 상태를 보존한다. 골격근량과 제지방량을 구분한다. 현재 결과와 결과지에 표시된 과거 기록을 병합하여 조회한다.
- HealthKit은 사용자 선택에 따라 체중·체지방률·제지방량·BMI·신장을 기록한다. 권한 또는 쓰기 오류와 별개로 DUNE 기록을 보존하고 재시도할 수 있게 한다.
- 기존 H01/H05/H06의 진입점과 수동 입력 흐름을 유지하고 H20·H21·H22의 검토, 상세, 추이를 연결한다. 기존 A03 근육맵의 앞뒤 경로를 다섯 부위로 묶어 판정을 표시한다. 원본 이미지나 회원 식별자는 저장하지 않는다.
- 포함된 과거 기록은 실제 추출한 검사 일시·체중·골격근량·체지방률만 저장하며 같은 측정 시각의 현재 기록을 중복 삽입하지 않는다.

## Approach

기존 모델에 필드를 추가하기보다 추가 엔티티와 body record UUID 연결을 사용한다. 기존 V21 모델 체크섬 보존, backup 허용 목록, CloudKit 기본값을 함께 적용한다. 파서는 의미가 명확한 라벨과 문서의 위치 정보로 숫자를 식별하고 범위 검증을 통과한 항목만 전달한다. 언어 미인식·낮은 신뢰도·날짜 불확실성을 리뷰에서 확인한다. HealthKit 쓰기는 기존 sync ID 계약을 확장한다.

| 대안 | 판단 |
|---|---|
| 단일 인바디 모델로 모든 기록 분리 | 통합 조회와 기존 소비자 유지가 어려움 |
| 기존 모델 필드 전부 확장 | 배포 모델 변경 범위와 마이그레이션 위험이 큼 |
| 연결된 추가 엔티티 | 채택. 기존 신체 기록과 인바디 상세의 연결을 명시한다. |

## Affected files

| File | Change |
|---|---|
| `DUNE/Domain/Models/InBodyReport.swift` | 공통 DTO 및 측정 검증 |
| `DUNE/Data/Services/InBodyReportRecognizer.swift`, `InBodyReportParser.swift` | 문서 가져오기/OCR/다국어 파싱 |
| `DUNE/Data/Persistence/Models/InBodyMeasurementRecord.swift`, `AppSchemaVersions.swift`, `AppOwnedBackup.swift` | 별도 저장 및 backup |
| `DUNE/Data/HealthKit/BodyCompositionWriteService.swift`, `HealthKitManager.swift` | 지원 필드 저장 |
| `DUNE/Presentation/BodyComposition/InBody*.swift` | 입력, 검토, 상세, 근육맵, 이력 |
| `DUNE/Presentation/Wellness/WellnessView.swift`, `BodyHistoryDetailView.swift`, `Components/WellnessBodySummaryCard.swift` | 기존 조회 및 진입 통합 |
| `Shared/Resources/Localizable.xcstrings`, project privacy strings | en·ko·ja UI 문구 |
| `DUNETests/`, `DUNEUITests/` | parser, data, HealthKit mapping, migration, UI |
| design map & releases docs | 시안 및 실제 화면 검증, 공지 대상 |

## Steps

1. 독립 파서, 보고서 DTO, 다국어 Vision OCR과 합성 테스트를 추가한다.
2. 추가 엔티티, 스키마 승격, backup/restore, 공통 record linkage와 선택적 HealthKit 동기화를 추가한다.
3. 승인된 기존 디자인 시스템 기반 입력·검토·저장·H21/H22 및 A03 근육맵을 구현하고 통합 이력과 웰니스 요약에 연결한다.
4. 문자열 카탈로그를 등록/정렬한다. 단위 테스트와 시뮬레이터 UI 핵심 경로를 실제로 확인하고 영향 플랫폼의 실제 디자인맵을 갱신한다.
5. 리뷰, 수정, solution, 릴리스 공지 여부, PR 및 일반 머지 조건을 검증한다.

## Edge cases and risks

| Case | Handling |
|---|---|
| 잘못된 숫자, 단위, 소수 구분, 표준범위 | 범위 검증 및 수정, 임의 값 생성 금지 |
| 다른 언어, 기기별 서식, 인식 실패 | Vision의 지원 언어와 명시 별칭, 수동 입력 fallback, 검토 단계 |
| 과거 검사 날짜 누락 또는 중복 | 유효한 시간만 사용, 기존 공통 값 보존, 중복 상세 방지 |
| 골격근량/제지방량 | 값과 저장 위치 분리, 기존 legacy 값 유지 |
| 권한 거부/부분 실패 | DUNE 저장 유지, 실제 HealthKit 결과 상태와 재시도 표시 |
| CloudKit/복구 | additive V22와 기본값, backup field whitelist 및 이전 archive 호환성 검증 |
| 사진의 개인 정보 | 온디바이스 처리, 원본/회원번호 미보관, 합성 fixture만 repo에 포함 |

## Testing strategy

- OCR parser unit tests KO/EN/JA 및 추가 언어, layout/order/decimal/date/invalid/partial/history. 입력 DTO 검증, sync sample 종류 및 metadata 검증.
- V21 이전 데이터 유지, 별도 모델·연결 저장 및 삭제·재개방, backup roundtrip.
- DUNEUITests: 기존 Wellness 진입, 사진/PDF/직접 입력 선택, 합성 OCR 검토·수정·저장·통합 이력·상세/부위 판정. 영향 UI 캡처를 디자인맵에 기록한다.
- 정확한 테스트 selector는 실제 test 파일에 맞춰 실행한다. 실제 카메라/HealthKit 권한은 시뮬레이터와 기기 조건에 따라 증거를 구분한다.

## Confidence

Medium. InBody270 구조는 확인했으나 언어별 다양한 실제 레이아웃과 기기의 카메라·HealthKit 동작은 테스트 fixture와 실기기 검증 범위가 다르다. 기본 인식 결과의 사용자 검토를 유지한다.

## 구현 검증

- iOS 빌드 성공. 관련 단위 테스트 48개, 7개 suite 통과.
- 일반 iPhone, iPad, Duo 접힘·펼침에서 합성 결과지의 가져오기, 두 건 저장, 이력 조회, 부위별 근육·체지방과 추이 확인. Duo는 실행 전후 각각 LCD와 LCD-1 활성 상태를 기록했다.
- [실제 화면 36장](../design/phone-design-map/actual/inbody-report-import-2026-12-19/index.html)과 [리뷰 기록](../reviews/2026-12-19-inbody-report-import.md), [해결책](../solutions/architecture/2026-12-19-inbody-report-import-unified-history.md)을 보존했다.
- 실제 카메라와 HealthKit 권한 쓰기는 별도 실기기 검증이 필요하다. 원본 이미지 OCR의 읽히지 않는 항목은 검토 화면에서 입력할 수 있다.
