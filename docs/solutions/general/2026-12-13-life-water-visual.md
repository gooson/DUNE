---
tags: [swiftui, water-intake, watchos, sheet, empty-state, accessibility, localization, xcuitest]
category: general
date: 2026-12-13
severity: important
related_files:
  - DUNE/Presentation/Life/WaterIntakeHero.swift
  - DUNE/Presentation/Life/LifeIntakeSection.swift
  - DUNE/Domain/Models/IntakeLedger.swift
  - DUNEWatch/Views/WatchIntakeView.swift
  - DUNEUITests/LifeIntakeUITests.swift
  - DUNEWatchUITests/WatchIntakeUITests.swift
related_solutions:
  - docs/solutions/architecture/2026-12-13-intake-identity-and-offline-watch-delivery.md
---

# 물 기록이 없는 날과 작은 Watch에서의 빠른 기록

## Problem

L01은 습관 고정 안내 다음에 물과 카페인을 같은 크기로 배치했다. 기록도 목표도 없는 날에는 대시와 미설정 안내가 반복됐다. 물 한 잔을 추가하려면 매번 입력 폼을 열어야 했다.

### Symptoms

- 카페인 바로가기로 처음 연 폼에 물과 mL가 표시됐다. 한국어의 물 선택지는 수상 스포츠를 뜻하는 ‘수상’으로 보였다.
- Watch 40mm에서는 저장 제목과 수량이 두 줄로 바뀌면서 백업 안내 아래로 버튼이 밀렸다. 되돌리기를 먼저 고친 뒤에도 전송 안내와 취소 후 다음 버튼이 일부 가려졌다.

### Root Cause

첫 입력 폼은 종류, 시각과 양을 별도 뷰 상태에 의존했다. 시트에 전달한 값에는 기록 ID만 들어 있었다. 공용 Water 키는 운동 분류와 음료가 공유했다. Watch는 한 화면에 들어갈 줄 수가 기기 폭과 경고 표시 여부에 따라 달라지는 점을 반영하지 못했다.

## Solution

| 대상 | 변경 | 확인할 결과 |
|---|---|---|
| LifeJournalSection, LifeHabitHeroView | 날짜 다음에 물을 놓고 빈 습관 요약의 고정 높이를 제거 | 습관을 고정하지 않아도 물 버튼이 보인다 |
| WaterIntakeHero | 빈 잔, 물방울, 수위로 상태를 구분하고 56pt 버튼을 10pt 간격으로 배치 | 목표 전에는 임의의 달성률을 만들지 않는다 |
| LifeIntakeSection | 오늘은 저장소로 바로 기록하고 지난 날짜는 양과 시각을 담은 `Page.form(FormDraft)`로 연다 | 첫 시트의 종류와 단위가 진입 버튼을 따른다 |
| WatchIntakeView | 물 52pt, 카페인 44pt, 간격 8pt로 배치하고 빠른 기록의 일일 합계를 한 번 계산 | 확인 화면에서 전송 상태, 되돌리기와 취소 후 빠른 기록 버튼을 읽고 누를 수 있다 |

### Key Code

```swift
func waterProgress(goal: Int?) -> Double? {
    guard let water, let goal, goal > 0 else { return nil }
    return Double(water) / Double(goal)
}
```

비율을 계산할 때는 포함된 기록만 더한다. 유리잔의 수위에만 `min(progress, 1)`을 적용한다. 예를 들어 목표 500 mL에 750 mL를 마시면 잔은 가득 차고 실제 비율은 150%로 남는다. 조회 실패 시에는 별도 재시도 화면을 표시한다.

## Prevention

- [ ] 앱을 처음 열고 카페인 바로가기를 누른다. ‘카페인’과 mg, 옆 선택지 ‘물’을 확인한다. 음료용 번역 키는 `Drinking water`를 사용한다.
- [ ] 미기록과 목표 미설정, 목표만 설정, 목표 초과를 구분한다. 2,000 mL 목표에서 250 → 750 → 250 mL와 13 → 38 → 13%를 검사한다.
- [ ] Watch 40mm와 46mm에서 백업 안내를 켜고 네 개의 빠른 버튼, 전송 문구와 되돌리기의 프레임을 확인한다. 취소 후 빠른 기록 버튼을 눌러 원래 화면으로 돌아간다.
- [ ] Duo 펼침은 앱이 열린 뒤 LCD-1 활성 상태를 확인하고 캡처한다. 검사 전후 패널 상태, 951×669pt 창과 2853×2007px 원본을 함께 대조한다.

## Lessons Learned

탭이 성공해도 폼의 기본값과 단위가 틀릴 수 있다. 버튼 존재 검사에는 선택 상태, 실제 저장량, 원본 캡처를 함께 둔다. Watch에서는 다음 동작까지 끝내야 경고와의 겹침을 찾을 수 있었다.

## 검증 범위

단위 검사 9건과 기기별 UI 14건을 확인했다. iPhone의 섭취 6건과 습관 2건, iPad 2건, Duo 접힘·펼침 각 1건, Watch 두 크기 각 1건이다. 같은 검사 재실행은 중복 집계하지 않았다. 첫 카페인 검사와 40mm 경고 검사는 실패 후 원인을 고쳤고 해당 기기에서 다시 통과했다. [실제 화면 30장과 출처](../../design/phone-design-map/actual/water-visual-2026-12-13/index.html)는 합성 기록을 사용했다. 실제 기기 간 전송, VoiceOver와 최대 글자 크기는 이번 실행에서 확인하지 않았다.

## 새 기능 공지 후보

`life-quick-water`는 대상 버전이 정해지면 공지한다. 공개 전 실제 페어링 기기와 큰 글씨에서 확인한다.

**물 한 잔을 바로 기록해요**

Life → 빠른 기록 → 수분 섭취에서 250 mL나 500 mL를 누르세요. 오늘 마신 양에 바로 더해져요. 다른 양은 ‘직접 기록’에서 입력하세요. 지난 날짜의 기록은 마신 시각을 확인한 뒤 저장해요.

| 원본 | 캡션 | 대체 텍스트 |
|---|---|---|
| [시작](../../design/phone-design-map/actual/water-visual-2026-12-13/iphone-ko-water-empty.png) | 오늘 마신 양을 선택하세요. | 빈 잔 아래에 250 mL와 500 mL 버튼이 있어요. |
| [결과](../../design/phone-design-map/actual/water-visual-2026-12-13/iphone-ko-water-250.png) | 잘못 눌렀다면 되돌리세요. | 합계 250 mL와 물방울 아래에 되돌리기가 보여요. |
| [Watch](../../design/phone-design-map/actual/water-visual-2026-12-13/watch40-250-confirmation.png) | Watch 홈에서 섭취 기록을 열고 양을 누르세요. | Watch에 저장한 양과 시각, iPhone 전송 대기 상태, 되돌리기 버튼이 보여요. |
