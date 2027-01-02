---
topic: 사진과 영수증 음식명 유지 및 영양 정보 연결
date: 2027-01-02
status: in-progress
confidence: high
related_solutions: [2026-12-30-meal-photo-suggestions, 2026-12-23-meal-nutrition-catalog-and-source-integrity]
related_brainstorms: []
---

# 사진 음식명과 영양 기준 분리

## Context
L30에서 선택한 식품 전체를 L27로 복사하고 L28 재검색도 같은 동작을 한다. 인식한 메뉴명과 옵션이 사라진다. [시안](../design/layout-map/meal-nutrition-link-proposal.html)을 적용한다. 관련 미완료 TODO는 없다.

## Requirements
- 단일 결과는 바로 L29로 이동한다. 여러 메뉴는 L30에서 포함 여부와 기준을 각각 정한다. 인식명 또는 사용자가 고친 이름을 기준으로 추천하며 선택 전에는 자동 연결하지 않는다.
- 추천, 검색, 변경, 해제, 이름만 기록, 저장 후 편집에서 기록명과 영양 기준을 구분한다. 사진과 설명은 편집 세션 안에서만 사용한다. 기존 수동 추가·영양표·바코드와 건강 앱 내보내기 계약을 유지한다.

## Approach
기존 로컬 MealItem 페이로드에 선택적 인식 경로 및 기준명을 보관하고 식품의 영양 스냅샷을 사용한다. 화면 상태에만 이름을 두면 재편집 때 사라지고 매번 DB를 참조하면 팩 삭제에 취약하다. CloudKit 및 SwiftData 스키마 변경은 없다.

## Affected Files
- MealNutrition.swift, MealPresentation.swift, MealPhotoSuggestions.swift, MealStore.swift의 소비자와 저장 경로
- MealEditorSheet.swift, MealCaptureSheet.swift, MealFoodSearchSheet.swift의 선택·표시 경로, Shared/Resources/Localizable.xcstrings
- MealNutritionTests.swift, MealRecognitionTests.swift, MealNutritionUITests.swift, 레이아웃 맵과 실제 화면 맵

## Implementation Steps
1. 인식명과 기준을 분리하고 원래 ID를 유지한다. 구버전 디코딩, 재저장, 양과 단위 변경을 검사한다.
2. 긴 메뉴의 주재료와 옵션을 구분해 제한된 검색을 실행한다. 실제 식품 팩과 잘못된 후보를 검사한다.
3. 단일 결과 추천과 양을 한 편집기에 모으고 다중 선택과 검색에도 같은 연결 규칙을 사용한다. 취소 시 변경을 폐기한다.
4. 영어·한국어·일본어, 접근성 식별자, 기존 사진 검증과 분리한 새 시나리오, 새 캡처 및 문서를 갱신한다.

## Edge Cases and Risks
- 동일 식품에 서로 다른 이름을 연결할 때 즐겨찾기와 최근 음식이 혼동되지 않아야 한다. 기록명 중복 정규화를 피한다.
- 표시 분량을 섭취량으로 추정하지 않는다. 단위가 다르면 기존 양을 비우며 이름만 기록하면 영양은 미상이다. 식품 추천을 찾지 못해도 검색·직접 입력을 제공한다.
- 인식 원문 전체나 결제 정보를 반환하지 않는다. 검색 결과 역전은 이름별 task 취소와 현재 입력 대조로 방지한다.

## Testing Strategy
- scripts/build-ios.sh, scripts/test-unit.sh의 MealNutritionTests, MealPhotoSuggestionTests, MealReceiptParserTests와 관련 신규 테스트
- scripts/test-ui.sh에서 해당 MealNutritionUITests 선택자를 실행한다. 식사 추가 → 사진 → 합성 인식 → 실 DB 선택 → 분량 → 저장 → 재편집과 연결 해제, 기존 복수 영수증과 일반 사진 경로를 확인한다.
- iPhone, iPad, Duo 접힘·펼침의 L30/L29/L27 화면을 새로 수집한다. 실제 사용자 사진과 개인 기록은 커밋하지 않는다.

## Confidence Assessment
기존 로컬 저장소와 선택 UI를 재사용한다. 이름과 기준을 별도로 저장하는 회귀 검증이 핵심이다.

## 검증 결과

- [구현과 재현 절차](../solutions/architecture/2027-01-02-meal-nutrition-link.md)와 [실제 시뮬레이터 76장](../design/phone-design-map/actual/meal-link-2027-01-02/index.html)을 연결했다. iOS 빌드, 선택한 단위 테스트 37건과 네 가지 화면 크기에서 24개 경로가 통과했다. 합성 인식 결과와 식품 팩을 사용했다.
- Life 문서의 JSON에 선택 키가 추가됐다. 기존 CloudKit 필드 정의는 변경하지 않았다. 개발·운영 스키마 조회 인증과 업데이트한 실기기 두 대의 양방향 확인이 남아 병합을 보류한다.
