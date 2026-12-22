---
tags: [swiftdata, healthkit, nutrition, food-catalog, gtin, foundation-models, vision, swiftui, accessibility, data-integrity]
category: architecture
date: 2026-12-23
severity: important
related_files:
  - DUNE/Data/Services/FoodCatalogStore.swift
  - DUNE/Data/Persistence/MealStore.swift
  - DUNE/Data/HealthKit/MealHealthService.swift
  - DUNE/Data/HealthKit/MealHealthWriter.swift
  - DUNE/Presentation/Life/MealEditorSheet.swift
  - DUNEUITests/MealNutritionUITests.swift
related_solutions:
  - docs/solutions/architecture/2026-12-13-intake-identity-and-offline-watch-delivery.md
  - docs/solutions/architecture/2026-12-21-inbody-source-aware-metric-history.md
---

# 식사 기록과 식품 DB, 원본 출처 정합성

## Problem

공개 식품 DB는 수만 행이고 개인 식사·혈당 기록은 건강 데이터다. 식품 이름만으로 제조사·표준량을 추정하거나 누락값을 0으로 저장하면 실제 섭취량과 출처가 바뀐다. HealthKit의 food correlation과 구성 영양 sample을 함께 조회할 때 같은 측정값이 반복 집계될 수도 있다.

실제 iPhone UI 테스트에서는 SwiftUI 컨테이너의 접근성 ID가 자식 버튼과 OCR 텍스트의 ID를 덮었고, 별도의 상태 프로퍼티로 다음 시트를 열면 최초 검색어와 사진 검토 자료가 전달되지 않았다. 저장은 성공하더라도 사용자가 검토해야 할 원본 근거가 화면에서 유실될 수 있는 상태였다.

## Solution

| 구성 | 해결 방법 |
|---|---|
| 공개 식품 DB | 원본 SHA256과 압축 팩 SHA256을 manifest에 기록한다. SwiftData의 이름·바코드 인덱스와 분리된 공개 캐시를 이용한다. 선택 팩은 기기에서 설치·제거하고 기록의 영양 스냅샷은 별도로 보존한다. |
| 개인 식사 원장 | 백업 제외 및 파일 보호가 적용된 로컬 SwiftData 저장소에 날짜, 분량, 영양값, 원본 ID, 출처를 저장한다. 미상 분량과 누락 영양소는 optional로 유지한다. |
| 식품 인식 | Foundation Models와 Vision을 기기에서 실행한다. 음식 후보와 OCR 결과는 확인한 다음 저장하며 사진 원본·인식 근거는 편집 세션에서만 유지한다. |
| HealthKit | 명시적 읽기·쓰기 권한과 food correlation 구성 sample UUID를 사용한다. 로컬 원장과 내보내기 대기열은 같은 SwiftData 트랜잭션에서 저장한다. 버전과 앱 자체 sync ID로 재시도·수정·삭제를 식별한다. |
| SwiftUI | `SearchRequest` 및 `ItemEditorRequest`에 검색어, 교체 대상, 식품, 사진 검토 데이터를 넣고 `.sheet(item:)`에 전달한다. AX 컨테이너에는 자식 ID 보존 방식을 적용하고 DisclosureGroup은 헤더에 ID를 직접 지정한다. |

### 데이터 크기 및 제공 범위

- 기본 국내 식품·원재료 23,373행, 822,848 bytes.
- 선택 국내 가공식품 50,000행, 2,572,991 bytes.
- 선택 USDA 586행, 27,305 bytes. 이 중 162개 고유 GTIN을 제품 검색에 제공한다.
- 합계 73,959행의 압축 리소스 3,423,144 bytes. 공개 팩은 앱 번들에 포함하고 기기에서 SwiftData 캐시를 생성한다. 설치된 캐시의 용량은 별도다.
- 현재 국내 원본의 GTIN 미제공 제품은 이름 검색, 포장 영양표 인식, 직접 입력으로 기록한다.

### Key code

```swift
.sheet(item: $searchRequest) { request in
    MealFoodSearchSheet(store: store, initialQuery: request.query) { item in
        // request.replacement와 선택한 식품을 사용한다.
    }
}
```

`MealEditorSheet`의 검토 자료를 포함한 요청도 동일한 방식으로 전달한다. 실제 시트의 헤더와 본문 AX ID를 분리하면 펼친 OCR 원문에 접근할 수 있다.

## Prevention

- [ ] 원본 DB의 제공 단위(g, mL)와 제공량을 기록에서 유지하고 누락을 별도 표현한다.
- [ ] 식품 팩 설치·제거 후 기존 식사 데이터와 즐겨찾기 출처를 다시 조회한다.
- [ ] HealthKit 권한별 부분 실패와 재시도에서 원본 식사 ID 및 기존 영양값이 유지되는지 확인한다.
- [ ] 시트 전환은 표시 데이터가 포함된 식별 가능한 요청으로 만들고 직접 진입·교체·취소·사진에서 이어진 진입을 검증한다.
- [ ] SwiftUI 그룹의 AX ID가 서로 덮이지 않는지 실제 계층과 스크린샷을 확인한다.

## Lessons Learned

압축 데이터와 설치된 DB 용량, 전체 제품 수와 실제 바코드 매핑 수를 따로 측정해야 한다. 카메라 및 자연어 모델의 식품 이름 후보는 사람이 검토하고 출처가 없는 영양 수치는 생성하지 않는다. 사진·바코드 전환은 실제 시뮬레이터 테스트에서만 드러난 오류였다. 입력값의 화면 표시와 저장 후 재조회, AX 계층 및 실제 PNG를 함께 남기면 원인을 확인하고 정확한 경로만 재실행할 수 있다.

식생활평가지수(KHEI)는 산출을 위한 식품군·영양 기록 완전성 계약이 필요해 준비 상태를 표시한다. 혈당은 Health에서 받은 원본 측정값과 식사 시각을 표시한다.

## Verification

- iOS 단위 테스트 30개를 통과했다. 전용 iPhone 17 iOS 27.3에서 변경 기능별 UI 경로 22개가 순차적인 실제 실패 수정 및 영향 경로 재검증을 거쳐 통과했다.
- [실제 캡처 및 테스트 출처](../../design/phone-design-map/actual/meal-nutrition-2026-12-23/index.html)는 각 실행의 기기, 소스 리비전, 테스트 결과 및 AX를 기록한다. 실패 실행의 부분 캡처는 해당 상태로 표시했다.
- 최종 main 통합 `af0f1c75d` generic iOS 빌드 통과. 공용 실행 잠금 해제 후 iPad UI 2/2, Duo 접힘 1/1·펼침 1/1을 통과했다. 펼침은 숫자 키보드의 완료 버튼이 시트 밖에 표시되어 AX frame의 실제 좌표를 터치하도록 테스트를 수정했다. 공식 display 조회에서 실행 전후 LCD·LCD-1 활성 상태 및 실제 화면과 AX를 확인했다. [기기별 대표 화면 범위](../../design/phone-design-map/actual/meal-nutrition-2026-12-23/device-coverage.json)를 보존했다.
- 합성 OCR, 카탈로그, HealthKit 접근 모델과 실제 iPhone 카메라·HealthKit 사용자 권한 및 혈당 기기 전송 검증은 구분한다.
- 미해결 P1/P2는 없다. P3는 음식 교체 검색의 초기 검색어와 선택 전 즉시 취소 조합을 별도 검증하는 항목이다. 검색 취소 버튼, 교체 후보 선택 후 취소 및 원본 재조회는 각각 통과했다.
