---
topic: Meal recording, nutrition and glucose
date: 2026-12-23
status: approved
confidence: medium
related_solutions:
  - docs/solutions/architecture/2026-12-13-intake-identity-and-offline-watch-delivery.md
  - docs/solutions/architecture/2026-12-19-inbody-report-import-unified-history.md
  - docs/solutions/architecture/2026-12-21-inbody-source-aware-metric-history.md
related_brainstorms: []
---

# Implementation Plan: 식사 · 영양 · 혈당

## Context

사용자가 승인한 Astra 통합 시안과 SwiftData 우선 설계. 원격 main 기준 1d0e569287537e8b5aed6255e6e9915f9a763c31. 식사 선택 및 편집은 Life의 날짜 선택을 공유하고 Wellness에서 기록 영양 합계, 7일도 함께 확인한다. 실제 시안에서는 6개 중 4개 음식 분류가 일치하고 5개의 무게가 미상인 합성 사진 실험을 확인했다. 모든 추론 후보는 검토가 필요하다.

## Requirements

- 검색, 최근·즐겨찾기, 사용자 직접 입력, 바코드·포장 영양표·식사 사진으로 여러 음식을 선택한다. 사용자가 식품 항목, 분량, 원본 기준량 및 시간을 확인하여 저장한다. 미상 분량/영양은 누락 처리하고 알려진 합계와 누락 수를 표시한다.
- SwiftData 식품 카탈로그와 개인 식사 스토어를 별도 구성. 공개 원본 ID, 단위, 값, 출처, 버전을 보존. 식품 카탈로그의 개별 모델과 관련 이름/GTIN 인덱스, 오프라인 import, 기본 검색, Core Spotlight 관련도 검색을 평가한다.
- HealthKit 명시적 접근으로 영양 읽기·선택 내보내기 및 혈당 읽기. 원본 UUID/출처/시각·단위를 표시. 자기 내보내기 복사본과 correlation 구성 sample 중복 합산 방지. 외부 중복 후보 확인. 혈당 공백 구분. 식품 데이터와 개인 기록의 저장소 및 전송 범위를 구분.
- 영양 점수는 KHEI 입력/기록 범위가 확정되지 않은 상태에서 산출 대기로 표시하고 기록 날짜와 필요한 근거를 설명. 혈당과 식사 시간의 관찰을 인과로 해석하지 않는다.
- iOS 27 iPhone/iPad/Duo, SwiftUI/Swift Charts. 기존 Life/Wellness 네비게이션, 테마와 수분·카페인 동작 유지. HealthKit과 실제 기기 권한은 확인 가능 범위를 명시. 개인 건강 레코드는 로컬 보호 저장소.

## Approach

| 후보 | 판단 |
|---|---|
| 기존 IntakeLedger에 식사 추가 | 물/카페인 단일 정수량의 Watch 계약과 복수 음식을 가진 식사 단위가 달라 독립 원장 도입. 날짜·편집·원자적 저장 패턴 재사용 |
| 원시 SQLite / FTS | 34만 합성 행 189MiB. SwiftData #Index 단순 검색 138MiB 및 GTIN 성공으로 SwiftData 우선. Core Spotlight 검색 품질은 별도 계측 |
| AI 수치 추정 | 검색 후보와 확인할 영양표 추출. 실제 영양 values는 원본 DB 및 사용자 확인. Foundation Models 미지원이면 수동 검색·OCR·직접 입력 |
| 글로벌 점수 | KHEI 14개 영역의 충분한 정보가 없는 기록에는 산출 대기. 기간별 기록과 관찰 데이터 제공 |

공개 출처: [K-FIND API](https://www.data.go.kr/data/15127578/openapi.do), [표준 음식](https://www.data.go.kr/data/15100070/standard.do), [RDA](https://www.nics.go.kr/food/kfi/fct/fctIntro/openApiLink), [USDA](https://fdc.nal.usda.gov/download-datasets/), [SwiftData](https://developer.apple.com/videos/play/wwdc2024/10137/), [Core Spotlight](https://developer.apple.com/documentation/corespotlight), [Apple image attachment](https://developer.apple.com/documentation/foundationmodels/attachment), [HealthKit food correlation](https://developer.apple.com/documentation/healthkit/hkcorrelationtypeidentifier/food), [혈당](https://developer.apple.com/documentation/healthkit/hkquantitytypeidentifier/bloodglucose), [KHEI](https://doi.org/10.4162/nrp.2022.16.2.233). 현재 직접 사용할 수 있는 실제 배포 데이터만 진짜 카탈로그에 포함. 인증 API 미승인, OFF 라이선스/API 조건 미확인 항목은 즉시 확보된 것으로 표현하지 않는다.

## Affected files

- DUNE/Domain/Models/MealNutrition.swift — 영양 기준 및 식사 item/record, 일자 집계.
- DUNE/Data/Persistence/MealStore.swift — 독립 로컬 SwiftData, 원자적 저장, 최근/즐겨찾기.
- DUNE/Data/Persistence/FoodCatalog* 및 Domain/Models/FoodCatalog* — 식품 원본 카탈로그, 검색, source/GTIN/serving.
- DUNE/Domain/Models/MealRecognition.swift, Data/Services/MealImageRecognizer.swift, MealNutritionLabelParser.swift 및 Presentation의 재사용 사진 입력 — Vision/온디바이스 Foundation Models.
- DUNE/Data/HealthKit/MealHealthService.swift, MealHealthWriter.swift, DUNE/Domain/Models/MealHealth.swift — 명시적 HealthKit 접근 및 출처·동기화.
- DUNE/Presentation/Life/LifeJournalSection.swift, Presentation/Life/Meal* — 날짜, 식사 내역·추가, 편집, 검색 및 소스 검토.
- DUNE/Presentation/Wellness/WellnessView.swift, Presentation/Wellness/MealNutrition* — 섭취 요약, 자료 충족, 혈당.
- DUNE/project.yml, InfoPlist.xcstrings, Shared/Resources/Localizable.xcstrings — 권한·en/ko/ja. 포맷터 및 추출 검증.
- DUNE/DUNETests/Meal*, DUNE/DUNEUITests/MealNutritionUITests.swift — 검증.
- docs/design/layout-map 및 phone-design-map — 새로운 L/H 화면 및 기존 root, 실제 캡처와 공지 대상 기록.

## Implementation steps / proof

1. 독립 도메인/스토어의 모델·검증·snapshot을 구현. 부분 영양 합산, 0 vs nil, 단위 변환, 자정 이동, 중복 및 실패를 단위 테스트. 기존 전역 AppSchema와 CloudKit에서 분리. 스크린 seed는 합성 실행 플래그에서만 제공.
2. 실제 공개 식품 원본 가져오기 및 카탈로그/검색, 최근·즐겨찾기와 바코드 조회. 출처/버전/기준량을 확인한다. 빠른 검색과 GTIN 실패 경로를 단위 테스트한다.
3. Life 식사 추가/편집/취소/삭제, 사진·바코드·영양표 확인 및 영양 summary. Wellness 하루와 최근 7일 기록, 혈당 타임라인 및 source. HealthKit 읽기/쓰기 접근 요청을 사용자 행동에서만 실행, 실패·미수신 상태 구분. 기존 효과와 별도 실제 기기 검증 필요.
4. 독립 UI 테스트: 식사 수동 입력 및 save/readback, 사진 후보/영양표 검토 fixture, 검색·즐겨찾기·날짜 변경·수정/삭제, Wellness summary/coverage 및 glucose 원본/공백. 사용자 화면을 건드리지 않는 소유 전용 기기 이용. targeted iPhone/iPad/Duo에서 캡처. 실기기 카메라, 실제 HealthKit 권한/내보내기 및 센서 수신은 사용자의 기록 없이 검증 가능한 범위를 구분한다.
5. branch 검증: `scripts/plan-ui-tests.py --base origin/main`, build-ios, 새/영향 unit/UI selectors, localization formatter check, 관련 실제 맵 capture/regeneration. 기존 Watch/Widget에 새 데이터 저장을 연결하지 않는 설계의 영향을 검토. 리뷰 5관점과 quality, Resolve, Compound, PR 일반 merge.

## Risks and edges

- 결측량 입력, 분량 basis g/mL 불일치, 음수/NaN, 알 수 없는 nutrition, 사진 미지원, 패키지 기준량 OCR 다중 열, GTIN checksum 미등록.
- 원장 저장 및 HealthKit 쓰기 일부 실패/재시도, 외부 sample 삭제 및 자기 샘플 중복, 접근 거절과 빈 결과 구분 불가능. 이미 저장한 로컬 레코드의 영양 snapshot을 카탈로그 갱신이 변경하지 않도록 한다.
- HealthKit 혈당은 시각이 있는 측정값만 표시하며 사용자 단위를 사용. source별 원본과 누락.
- 국내 데이터 계약/라이선스 및 전체 제품 커버리지는 실제 확보한 범위로 기록. 기본 offline catalog에 배포 가능한 검증 데이터만 사용한다.
- 신규 화면에서는 그리드/리스트가 narrow/wide 및 라이트/다크에서 읽히는지 확인하고 localization과 접근성 테스트 보존.

## Confidence

시안 승인 완료. 로컬 SDK, 실제 합성 추론, SwiftData 합성 벤치마크를 선행 확인했다. 앱 내 기능과 HealthKit 실제 사용자 data write/read, 물리 기기, 카탈로그 전체 실측은 이번 구현·검증에서 확인한다.
