---
topic: Meal capture source tiles
date: 2027-01-02
status: approved
confidence: high
related_solutions: [2026-12-30-meal-photo-suggestions]
related_brainstorms: []
---

# L30 식사 사진 선택

## Context
기준 c0f6bf66e. L27에서 선택 두 개만 있어도 빈 전체 시트가 뜨며 자개 원화가 버튼을 가린다. 승인된 가로 타일형을 적용한다. 관련 TODO나 별도 선택창 계획은 없다.

## Requirements
식사 사진과 같은 화면을 공유하는 영양표, 바코드에서 두 타일과 닫기를 제공한다. 닫기와 피커 취소는 입력 중인 식사를 유지한다. 선택한 사진만 기존 L30 분석과 검토로 넘긴다. 사진을 영구 저장하지 않는다.

## Approach
에디터에 붙인 단일 표시 소유자가 선택창이 닫힌 뒤에만 다음 요청을 소비한다. 고정 지연은 기기마다 다른 전환 종료를 보장하지 못한다. 기존 전체 화면은 검토에만 쓴다. 기존 식품 후보와 분량 확인, 저장 규칙을 유지한다.

## Affected Files
- DUNE/Presentation/Life/MealEditorSheet.swift 및 Nutrition/MealCaptureSheet.swift 및 테스트 전용 합성 입력
- DUNEUITests/MealNutritionUITests.swift, 관련 DUNETests 파일
- docs/design/layout-map/meal-nutrition.md 및 phone-design-map의 L30 캡처와 색인

## Implementation Steps
1. 레이아웃 맵에 시트와 취소 동작을 기록하고 테마 강조색과 동일한 두 열을 구현한다. 글자가 커지면 콘텐츠 높이를 조정한다.
2. 취소, 카메라 미지원, 사진 인식 결과를 분리한다. 기존 결과 확인 이후의 흐름을 점검한다.
3. scripts/build-ios.sh와 관련 selector만 실행한다. iPhone, iPad, Duo 양쪽에서 새 캡처를 확인한다.

## Edge Cases / Risks
중복 탭과 늦은 권한 응답은 중복 표시 위험이 있어 요청을 한 번만 소비한다. 촬영 불가 때는 사진 보관함으로 복구한다. 시뮬레이터에서 실제 촬영은 검증할 수 없다.

## Testing Strategy
전용 기기에서 scripts/test-unit.sh 및 scripts/test-ui.sh로 선택 분기, 타일 위치, 닫기, 피커 취소, 카메라 대체 경로, 합성 분석과 편집 복귀를 확인한다. 저장 및 재조회는 기존 식사 테스트를 사용한다. 다른 플랫폼이나 DB 스키마 변경은 없다.

## Confidence Assessment
기존 편집기 시트의 onDismiss 방식과 사진 분석 경로를 활용한다. 기존 기능의 진입 UI 변경으로 별도 새 기능 공지에서 제외한다.
