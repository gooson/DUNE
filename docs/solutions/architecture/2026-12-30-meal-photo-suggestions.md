---
date: 2026-12-30
category: architecture
tags: [nutrition, foundation-models, swiftdata, food-catalog]
status: implemented
severity: important
related_files: [DUNE/Data/Services/MealImageRecognizer.swift, DUNE/Presentation/Nutrition/MealPhotoSuggestions.swift, DUNE/Presentation/Nutrition/MealCaptureSheet.swift, DUNE/Data/Persistence/MealStore.swift]
---

# 식사 사진의 관찰 결과와 식품 선택 분리

## 문제

여러 음식이 한 접시에 담겼을 때 모델이 반환한 일반명이나 무의미한 단어가 그대로 편집기에 들어갔다. 같은 이름으로 표시된 음식도 실제 위치나 토핑이 달라 서로 구분할 수 있어야 한다.

## 구현

- Life → 식사 추가 → 식사 사진에서 기기에 내장된 Apple 모델로 접시 전체를 한 번 읽는다. 위치와 외형을 먼저 받고 이름, 개수, 표시 중량을 검증한다. 같은 이름이어도 독립된 ID로 유지한다.
- 같은 모델의 별도 텍스트 세션에서 위치, 설명, 이름만 번역한다. 사용할 수 없는 번역이나 행 수 불일치는 원문으로 복귀한다. 사진과 개인 기록은 번역에 보내지 않는다.
- 기존 식품 검색에서 이름으로 찾고 외형 단서와 최근 30끼의 확인된 음식별 사용 빈도, 즐겨찾기를 이용해 중복 없는 후보를 최대 세 개까지 보여 준다. 일반명만으로 속재료를 구별하기 어려운 페이스트리는 구체적인 제품을 억지로 채우지 않는다. 추천 제품의 출처는 비교용이며 실제 브랜드를 인식했다는 뜻이 아니다.
- 선택 전에는 영양값을 채우지 않는다. 선택을 취소하거나 추천이 없어도 원래 후보를 직접 고칠 수 있다. 지난번 먹은 양은 복사하지 않는다. 총중량 표시가 없을 때 확인한 개당 무게와 현재 개수가 모두 있어야 총량을 추정한다. 묶음 중량과 100g당 영양 기준은 개당 무게로 간주하지 않는다.
- 저장 전 L29에서 항목별 확인을 유지한다. 사진과 인식 설명은 편집 중에만 보유한다. 추가 모델, 다운로드, 새 DB 스키마가 없다.

## 검증과 한계

Mac에서 첫 번째 첨부 사진만 사용하고, 기존 식사 기록과 선택 팩 없이 앱의 인식·검색 코드를 실행했다. 좌상단은 타르트와 에그타르트 후보, 우상단은 페이스트리와 다른 브랜드의 크럼블 제품 후보였다. 아래 두 개는 페이스트리로 유지했다. 네 항목 모두 개수 1, 중량 미상이다. 메뉴판과 수동 영역 분리는 사용하지 않았다. 단일 사례로 기기별 정확도를 추정할 수 없다.

회귀 검사는 MealPhotoSuggestionTests에서 이름·개수·중량 검증, 관련 없는 음식, 중복·순위, 이전 분량 재사용 방지를 다룬다. 합성 사진 응답을 쓰는 MealNutritionUITests의 testKoreanPhotoSuggestionsAndPieces와 testSyntheticPhotoCandidateReview는 실제 DB 선택이 있는 경우와 직접 수정 경로를 분리한다.

공지 대상은 기존 사진 인식 품질 개선으로 별도 신규 기능 공지에서 제외했다.
