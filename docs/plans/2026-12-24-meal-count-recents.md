---
tags: [meal, search, quantity, nutrition]
date: 2026-12-24
category: plan
status: implemented
confidence: high
related_solutions: [2026-12-23-meal-nutrition-catalog-and-source-integrity]
related_brainstorms: []
---

# 식사 기록의 개수와 최근 음식

## Context

12월 23일 식사 기능의 후속 변경이다. L28은 검색어가 있으면 최근 기록을 숨긴다. L27에서 같은 빵을 여러 번 넣으면 행이 늘어난다. 이디야 소금빵은 100 g당 318 kcal, 단백질 9.23 g이고 포장량은 65 g이다.

## Requirements

- 최근 식사 순서대로 음식과 마지막 양을 보여주고 이름 검색에도 적용한다. 즐겨찾기와 바코드 검색을 지원한다.
- 분량이 확인된 음식은 한 행에서 개수를 바꾸고 총량과 영양 합계를 즉시 반영한다. 반 개와 직접 무게 입력을 지원한다.

## Approach

기존 g 기반 영양 계산을 재사용하고 개당 무게를 선택적으로 저장한다. 개수는 총량으로 계산한다. 포장량을 자동으로 1개로 해석하는 방식은 묶음 포장에서 오해를 낳아 사용자가 선택하는 방식으로 결정했다. 과거 중복은 동일한 식품과 포장량을 확인하고 사용자가 한 줄로 묶기를 선택한 뒤 편집용 복사본에서 합친다.

## Affected Files

| 파일 | 작업 |
|---|---|
| MealNutrition.swift, MealStore.swift | 개수와 최근 기록, 이전 JSON 호환 |
| MealEditorSheet.swift, MealFoodSearchSheet.swift, MealPresentation.swift | L27~L29 조절과 검색, 표시 이름 |
| Shared/Resources/Localizable.xcstrings | 한국어, 영어, 일본어 |
| MealNutritionTests.swift, MealNutritionUITests.swift | 단위·UI 테스트 |
| docs/design, docs/solutions | 배치, 실제 캡처, 회귀 방지 |

## Implementation Steps

1. 제품 ID, 기준 영양값, 무게가 같은 개수 입력을 통합한다. 이전 기록은 사용자 확인 후 묶는다. 개당 무게와 총량을 검증하고 저장 후 다시 읽는다.
2. 최근 기록을 식사 시각으로 정렬하고 검색어를 정규화한다. DB 결과와 중복을 제거하고 기존 즐겨찾기와 바코드 경로를 유지한다.
3. 음식 편집에서 개수와 g를 전환하고 편집 목록에서 증감한다. 항목별 합계와 식사 합계를 검증한다.
4. 영향을 받는 화면의 XCTest와 실제 캡처를 확인하고 디자인맵과 해결책을 갱신한다.

## Edge Cases

미상, mL, 가져온 절대 영양값, 서로 다른 출처, 변경된 기준 영양값은 개수 통합에서 제외한다. 교체 후 취소는 원래 음식을 복원한다. 검색어 변경 중 이전 결과를 선택할 수 없게 한다.

## Testing Strategy

- 단위 테스트에서 4개, 3개, 반 개, 이전 JSON, 총량 한도, 최근 항목 중복과 식사 시각을 확인한다.
- UI 테스트에서 실제 소금빵 검색, 분량 변경, 저장과 재조회, 최근 검색 및 기존 수동 입력·즐겨찾기·바코드 경로를 확인한다.
- 전용 기기별 L27~L29 PNG와 AX를 확인한다. 식사 기능에 대한 기존 안내가 있어 이번 변경은 별도 신규 기능 공지 없이 개선 기록으로 남긴다.

## Risks

포장량 오인과 잘못된 통합이 영양 합계에 영향을 줄 수 있다. 명시적 선택, 원본 스냅샷 비교, 이전 기록의 취소 및 재조회 검증으로 방지한다.

## Confidence Assessment

기존 MealItem과 식품 DB의 실제 레코드에서 기준량과 영양값을 확인했다.
