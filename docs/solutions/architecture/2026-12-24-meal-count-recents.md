---
tags: [swiftui, nutrition, meal, food-catalog, search, portion, accessibility, xctest]
date: 2026-12-24
category: architecture
status: implemented
severity: important
related_files: [DUNE/Domain/Models/MealNutrition.swift, DUNE/Data/Persistence/MealStore.swift, DUNE/Presentation/Life/MealEditorSheet.swift, DUNE/Presentation/Life/MealFoodSearchSheet.swift]
related_solutions: [2026-12-23-meal-nutrition-catalog-and-source-integrity]
---

# 식사 기록에서 개수와 총무게를 함께 관리하기

## Problem

이디야 소금빵을 65 g씩 네 번 기록하면 같은 음식이 네 행으로 나타났다. 음식 검색은 검색어를 입력하는 순간 최근 기록을 숨겼다. 식품 DB의 포장량은 묶음일 수 있어 사용자가 개당 무게를 확인할 수 있어야 한다.

## Solution

- `MealItem.gramsPerPiece`는 선택값이다. `withPieces`는 0.5개 단위의 개수와 양의 무게로 총 g을 계산한다. 영양값은 기존 기준량과 총 g을 사용한다. 누락 성분은 미상으로 유지한다.
- 식사 편집에서 일치하는 개수 입력을 합친다. 이전 JSON의 반복 항목은 같은 제품 ID, 동일한 영양 스냅샷, 동일한 포장량의 빵에 한해 묶기 버튼으로 제안한다. 새 기록의 직접 g 입력은 `hasExplicitPortions`로 구분한다.
- `MealStore.recentFoods()`는 최근 식사 30건에서 최대 20개 음식을 식사 시각순으로 읽는다. `MealFoodSearchSheet`는 검색어와 일치하는 최근 기록을 먼저 표시하고 보이는 제품만 DB 결과에서 제외한다. 바코드는 기존 조회 경로를 사용한다.
- 식품 이름은 표시용 `displayName`에서만 정리한다. 개수 편집이 유효하지 않으면 확인과 식품 교체를 잠시 비활성화한다.

## Prevention

- 같은 이름의 다른 제품, 개당 무게가 다른 경우, 미상 분량, mL 및 건강 앱 기록을 분리한다. 저장 후 다시 열어 개수와 영양값을 확인한다.
- 시트 안에 표시된 버튼을 대상으로 삼고, 폼을 스크롤한 뒤에는 버튼이 내비게이션 바 아래에 있는지 확인한다. 접힌 Duo에서 검색창이 접혀 있으면 검색 버튼을 눌러 연다.
- `MealNutritionTests`와 `MealNutritionUITests`의 개수, 최근 음식, 예외 입력 경로를 함께 확인한다.

## Lessons Learned

65 g을 네 번 먹으면 260 g이다. 100 g당 318 kcal인 음식은 826.8 kcal로 표시된다. 이진 부동소수점 계산값은 826.8000000000001이므로 수치 허용 오차와 화면 포맷을 함께 검사한다. 3개는 195 g, 620.1 kcal다.

## Verification

iOS 빌드 및 식사 단위 9건, 식품 DB 7건을 확인했다. 전용 iPhone 17에서 UI 11개, iPad Pro 13형과 Duo 접힘·펼침에서 각각 2개 경로를 통과했다. 마지막 이름 보존 변경은 iPhone의 관련 3개 경로로 재검증했다. 실제 기기와 HealthKit 실계정은 미검증이다. [화면 67쌍과 검증 출처](../../design/phone-design-map/actual/meal-count-recents-2026-12-24/index.html)

기존 식사 기능의 입력 개선으로 분류했다. 별도 신규 기능 공지 대상에서 제외했다.
