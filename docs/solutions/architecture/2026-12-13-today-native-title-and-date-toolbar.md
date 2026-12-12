---
tags: [swiftui, today, navigation, accessibility]
date: 2026-12-13
category: architecture
severity: minor
related_files:
  - DUNE/Presentation/Dashboard/DashboardView.swift
  - DUNEUITests/Visual/TodayReadingUITests.swift
  - DUNEUITests/Full/TodaySettingsRegressionTests.swift
related_solutions:
  - docs/solutions/performance/2026-10-24-today-scroll-root-cause.md
---

# Today의 제목과 날짜 선택 분리

## Problem

Today에서 제목 영역의 날짜 버튼 때문에 첫 화면은 작은 제목으로 열렸다. 과거일을 조회하면 탭 제목도 날짜로 바뀌었다. 다른 탭의 제목은 시스템 내비게이션이 관리했다.

## Solution

Dashboard가 `.principal` 배치의 버튼에 날짜와 제목을 모두 넣고 인라인 표시를 강제했다. 탭 루트의 기존 시스템 제목 경로에 `Today`를 지정하고 날짜 선택을 `.topBarLeading`에 배치했다. 시스템이 스크롤 위치에 맞춰 제목을 접고 펼친다.

```swift
.englishNavigationTitle("Today")
.navigationBarTitleDisplayMode(.large)
.toolbar {
    ToolbarItem(placement: .topBarLeading) {
        Button { showsDatePicker = true } label: {
            Image(systemName: "calendar")
        }
        .accessibilityLabel("Select date")
        .accessibilityValue(displayedDateAccessibilityValue)
    }
}
```

달력 버튼은 기존 시트를 연다. 과거 보기의 첫 줄은 조회일과 오늘 복귀를 표시한다. 달력의 접근성 값은 기존 번역의 ‘오늘’ 또는 연도가 포함된 조회일을 전달한다. 같은 월·일의 서로 다른 연도를 음성으로 구분할 수 있다.

## Prevention

- 제목과 액션은 서로 다른 접근성 요소로 확인한다. 날짜를 고른 뒤에도 내비게이션 제목은 Today이고 날짜 버튼과 과거 요약은 같은 조회일을 가리킨다.
- 실제 스크롤을 사용해 처음, 스크롤 후, 다시 상단 세 상태의 제목과 달력 좌표를 비교한다. 첫 카드가 정상 위치로 돌아오고, 당겨서 새로고침한 뒤 다시 스크롤되는지도 확인한다.
- 탭 제목은 고정 영어 규칙을 적용한다. 날짜 버튼의 레이블과 상태에 기존 현지화를 사용한다.

## 빌드에서 함께 발견한 문자열 추출 문제

원격 기준점의 수분 기록 버튼 두 개가 정수 보간을 객체 형식으로 자동 추출해 빈 중복 키를 만들었다. 정수 보간을 `%lld`로 지정해 등록된 번역을 재사용한다. 소스 추출 검사는 두 문구가 정확한 정수 키를 추출하고 중복 키를 다시 만들지 않는지 검사한다.


## Lessons Learned

402pt iPhone의 짧은 당김 시작점이 XCTest용 가운데 새로고침 버튼을 밟았다. 스크롤 길이와 속도는 유지하고 시작점을 버튼 밖으로 이동했으며 좌표가 버튼 프레임 밖인지 테스트한다. 테마 선택에 따른 시스템 아이콘 확인 창은 실제 화면을 저장하기 전에 닫는다.

## Verification

표준 iOS Simulator 빌드 및 문자열 카탈로그 검사 13개가 통과했다. iPhone 4개, iPad 1개, Duo 접힘·펼침 각 1개로 중복을 제외한 XCTest 7개가 통과했다. iPhone의 Today 제목 접근성 높이는 40.7 → 20.7 → 40.7pt였으며 달력 원점은 x20, y66pt로 유지됐다. Duo에서는 시스템 레일의 달력과 활성 LCD·LCD-1을 확인했다. [T03·T20·T21 원본 16장과 실행 출처](../../design/phone-design-map/actual/today-navigation-2026-12-13/index.html)

원격 main `1b69a4d14`의 Today 에너지·브리핑 배치를 통합한 뒤 날짜 탐색 네 기기와 iPhone 스크롤을 다시 검사해 5개가 통과했다. 갤러리의 16장은 통합 빌드 `fa6dbcab7`에서 다시 저장한 화면이다.
