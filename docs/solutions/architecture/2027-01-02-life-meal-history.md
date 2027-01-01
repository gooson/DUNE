---
tags: [life, meal, nutrition, history, swiftui, calendar, accessibility]
category: architecture
date: 2027-01-02
severity: important
related_files:
  - DUNE/Presentation/Life/LifeMealSection.swift
  - DUNE/Domain/Models/MealNutrition.swift
  - DUNE/Presentation/Life/MealEditorSheet.swift
  - DUNEUITests/MealNutritionUITests.swift
---

# Life 식사 기록의 날짜 선택과 다시 기록

## Problem

Life에서 한 날짜만 조회해 오늘이 비어 있으면 지난 식사를 찾기 어려웠다. 식사 복사본을 음식이 채워진 기존 기록으로 취급하면 편집기가 변경 없는 저장을 건너뛰었다. 실제 UI에서 복사본이 수정 화면으로 열리는 오류도 확인했다.

## Solution

MealHistory는 로컬 날짜를 기준으로 식사를 묶는다. 평균은 선택한 영양소의 관측값만 포함하며 0도 보존한다. 그래프와 목록은 같은 일별 합계를 사용한다. 30일 조절 막대는 해당 범위의 데이터가 준비됐을 때만 노출한다.

EditorRequest에 식사와 신규 여부를 함께 전달한다. 다시 기록은 새 식사와 새 음식 ID를 생성하며 가져온 원본은 제외한다. 저장이 성공하면 저장된 날짜를 선택하고 저장소 revision에 따라 이력을 다시 읽는다.

## Prevention

날짜 범위 양쪽 경계와 각 일자의 키를 startOfDay로 정규화한다. 식사 편집기에서 수정 없이 저장한 복사본을 다시 열고 원본도 조회한다. 달력 테스트는 Life 날짜 선택기와 구분되는 레이블로 찾는다.

## Lessons Learned

날짜 조절 막대는 짧은 이동만으로 검증하기 어렵다. 중간 날짜로 이동해 선택 날짜와 빈 상태를 확인하고 막대를 직접 눌러 일별 기록이 돌아오는지 검증한다. 그래프의 날짜 선택은 Life 전체 날짜와 독립적이므로 각 추가·가져오기 동작에 대상 날짜를 표시한다.
