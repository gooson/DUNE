---
tags: [swiftui, meal-photo, photos-picker, sheet, on-dismiss, retake, xcuitest]
category: architecture
date: 2027-01-02
severity: important
related_files:
  - DUNE/Presentation/Life/MealEditorSheet.swift
  - DUNE/Presentation/Nutrition/MealCaptureSheet.swift
  - DUNETests/MealRecognitionTests.swift
  - DUNEUITests/MealNutritionUITests.swift
related_solutions:
  - docs/solutions/testing/2026-03-22-quick-start-picker-presentation-contract.md
---

# 식사 사진 선택창을 닫은 뒤 시스템 피커 열기

## Problem

### Symptoms

Life에서 식사 사진을 열면 두 가지 선택지만 있는 화면이 거의 전체 높이를 차지했다. 자개 테마에서는 사진 선택 버튼 일부가 배경 그림에 가려졌다.

### Root Cause

입력 방법 선택과 사진 분석 결과 검토가 한 시트에 있었다. 사진이 없는 상태에서도 검토 화면의 크기와 배경이 적용됐다. 이 시트를 닫으면 내부에 연결한 피커의 표시 주체도 사라진다.

## Solution

### Changes Made

| 파일 | 변경 | 이유 |
|---|---|---|
| MealEditorSheet.swift | 편집기에 MealCaptureFlow 연결 | 선택창이 닫힌 뒤에도 피커를 표시할 주체를 유지한다. |
| MealCaptureSheet.swift | 선택 타일과 검토 화면 분리 | 내용에 맞게 높이를 정하고 사진을 받은 뒤에만 검토를 시작한다. |
| MealRecognitionTests.swift | 취소와 중복 탭 검사 | 한 번 선택한 동작은 한 번만 실행한다. |
| MealNutritionUITests.swift | 실제 보관함과 시트 손잡이 조작 | 시스템 전환과 재선택을 검증한다. |

### Key Code

```swift
.sheet(item: $mode, onDismiss: {
    failure = nil
    action = handoff.take()
}) { current in
    MealSourceSheet(mode: current, failure: failure) { choice in
        handoff.select(choice, for: current)
        mode = nil
    }
}
```

닫기나 아래로 밀기에는 예약한 동작이 없어 편집 화면이 유지된다. 카메라를 쓸 수 없으면 해당 모드의 선택창으로 돌아가 사진 선택을 안내한다. 재선택 시 한 바인딩의 이미지 요청을 교체하고, 검토가 끝나면 요청을 해제한다.

## Prevention

- [ ] 사진 선택 전에는 가로 타일이 보이고, 보관함이 열리면 선택창이 사라지는지 확인한다.
- [ ] 피커의 개인정보 안내로 사진 위치가 달라질 수 있다. 접근성 기록에서 실제 사진 셀을 찾아 누른다.
- [ ] 서로 다른 사진을 선택하고 미리보기 픽셀이 바뀐 뒤 검토 버튼이 활성화되는지 확인한다.
- [ ] Duo에서는 회전한 창의 좌표계로 버튼 전체가 보이는지 확인한다.

## Lessons Learned

분석 대역이 매번 같은 음식명을 반환하면 이전 결과만으로도 검사가 통과할 수 있다. 사진 교체와 분석 완료를 따로 검사한다. iPhone의 보관함 선택·재선택과 취소, iPad 및 Duo 양쪽의 레이아웃과 카메라 미지원 상태를 시뮬레이터에서 확인했다. 실기기 촬영은 별도 확인 대상이다.
