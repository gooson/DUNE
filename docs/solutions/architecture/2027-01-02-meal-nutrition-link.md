---
tags: [meal, photo-recognition, receipt, nutrition, food-catalog, swiftui, codable]
category: architecture
date: 2027-01-02
severity: important
related_files: [DUNE/Domain/Models/MealNutrition.swift, DUNE/Presentation/Life/MealPresentation.swift, DUNE/Presentation/Life/MealEditorSheet.swift, DUNE/Presentation/Life/MealFoodSearchSheet.swift, DUNE/Presentation/Nutrition/MealPhotoSuggestions.swift, DUNE/Presentation/Nutrition/MealCaptureSheet.swift]
related_solutions: [2026-12-30-meal-photo-suggestions, 2026-12-23-meal-nutrition-catalog-and-source-integrity]
---

# 사진에서 읽은 음식 이름을 보존하고 영양 정보만 연결하기

## Problem

### Symptoms

식사 사진에서 긴 메뉴를 읽고 추천 식품을 선택하면 식사 추가와 내역에 짧은 식품명만 남았다. 이름이 같은 식품을 검색해서 선택할 때는 손실을 발견하기 어려웠다.

### Root Cause

사진 후보를 검토할 때 선택한 식품 전체를 복사했다. 영수증의 옵션이 포함된 메뉴 줄은 사진을 검토하는 동안에만 남았다. 검색으로 식품을 바꿀 때도 기존 기록명과 식품명을 구분하지 않았다.

## Solution

| 변경 위치 | 동작 |
| --- | --- |
| MealPresentation, MealNutrition | 인식 경로와 영양 기준명을 선택 필드로 저장한다. 기존 저장본은 두 키가 없어도 읽힌다. 검증된 영수증 메뉴 줄은 괄호까지 기록명으로 사용한다. |
| MealPhotoSuggestions | 원문과 주메뉴를 먼저 검색한다. 보조 단어는 정확히 일치하는 식품으로 제한한다. 검색어는 최대 6개, 추천은 최대 3개다. 영양값이 없는 과거 기록은 후보에서 뺀다. |
| MealCaptureSheet | 한 음식은 바로 편집한다. 여러 음식은 항목별 선택과 영양 기준을 따로 관리한다. 제외한 행은 추가하지 않는다. |
| MealEditorSheet, MealFoodSearchSheet | 추천과 검색 모두 편집 중인 음식에 기준을 연결한다. 검색 시트는 편집기가 열고, 확인을 눌러야 식사에 반영한다. 사진 원본은 식사에 저장하지 않는다. |

```swift
var linked = food
linked.id = id
linked.name = name
linked.recognizedFood = true
linked.nutritionReferenceName = food.nutritionReferenceName ?? food.displayName
linked.isEstimated = true
linked.quantity = unit == food.unit ? quantity : nil
```

선택한 식품의 단위, 출처, 기준량, 표시 분량과 영양값을 복사한다. 같은 단위로 입력한 섭취량은 유지하고 단위가 달라지면 재입력한다. 연결을 해제하면 영양값과 기준을 지우고 입력한 양은 남긴다. 단일 사진에서 개수만 인식했을 때는 사용자가 개당 무게를 확인한다. 사용자가 비운 양이 재선택으로 자동 복원되는 문제를 피하기 위한 선택이다.

## Prevention

- 표시 이름과 다른 영양 기준을 선택하고 저장 후 재편집한다. 예를 들어 닭백숙 표시 분량 610 mL의 절반은 305 mL다. 원래 메뉴명을 유지한 채 누룽지로 변경하거나 연결을 해제한다. 검색과 편집을 각각 취소하고 원래 상태를 확인한다.
- 이름 수정 후 추천이 없을 때와 사진 1장에 음식이 여럿일 때도 검사한다. 추천 항목은 음식 행과 후보 순번으로 구분한다. 날씨에 쓰는 Clear와 음식 이름 지우기는 번역 키를 구분한다.
- [실제 화면과 출처](../../design/phone-design-map/actual/meal-link-2027-01-02/index.html)를 [설계 시안](../../design/layout-map/meal-nutrition-link-proposal.html)과 구분한다. 식사 단위 27건, Life 문서 10건, iPhone 9개 경로와 iPad·Duo 외부·내부 각 5개 경로를 확인했다. 최초 실패는 원인을 수정한 뒤 해당 경로만 다시 검사했다. 일반 사진 복수 행과 지우기 버튼의 한국어 접근성 이름은 iPhone에서만 추가 확인했다.
- 실제 계정에서는 Life 문서의 DUNELife.journal Asset에 두 선택 필드도 포함된다. 저장 형식의 변경이므로 개발·운영 스키마를 조회하고, 업데이트한 두 기기에서 별도 계정으로 양방향 저장·수신·편집·삭제와 오류 표시를 확인하기 전에는 병합과 출시를 보류한다. 로컬 문서 왕복 검증으로 실기기 검증을 대체할 수 없다.

## Lessons Learned

목록과 재편집 화면을 모두 확인해야 저장된 이름과 일시적인 사진 설명을 구분할 수 있다. 과거 기록에서 이미 사라진 원래 메뉴명은 추측해서 복구하지 않는다.

## 새 기능 공지 초안

공지 후보로 분류했다. 실제 등록은 동기화 검증 후 결정한다.

**사진에 적힌 음식 이름으로 기록해요**

Life → 식사 추가 → 식사 사진에서 사진이나 영수증을 선택하세요. 음식 아래에서 비슷한 식품을 고르면 이름은 그대로 두고 영양 정보만 연결해요. 먹은 양을 선택하고 확인한 다음 저장하세요.

[추천](../../design/phone-design-map/actual/meal-link-2027-01-02/phone/L29-meal-single-suggestions.png) · [분량 확인](../../design/phone-design-map/actual/meal-link-2027-01-02/phone/L29-meal-single-half.png) · [식사 추가](../../design/phone-design-map/actual/meal-link-2027-01-02/phone/L27-meal-single-editor.png)
