---
tags: [xcuitest, duo, hit-testing, whats-new, navigation-bar]
category: testing
date: 2026-12-30
severity: important
related_files:
  - DUNEUITests/Smoke/SettingsSmokeTests.swift
related_solutions:
  - 2026-10-29-simulator-keyboard-and-visible-form
---

# Duo 펼침에서 이전 버전의 가려진 항목 탭

## Problem

설정에서 이전 버전을 펼친 뒤 1.0.0의 붉은 호흡을 선택하면 1.1.0 상세가 열리거나 최신 공지 목록으로 돌아갔다. 두 버전에 같은 기능이 포함되어 있어 먼저 연 그룹을 접지 못하면 같은 식별자가 남는다.

1.1.0을 접었을 때도 실패한 실행의 XCTest 합성 이벤트는 (156.5, 48.5) 지점을 탭했다. 접근성 기록에서 상단 바는 세로 24~82pt에 걸쳐 있었다. 스크롤 직후 버튼의 일부가 보여도 기본 탭 위치는 바 뒤에 놓일 수 있었다. 머리말만 보정하면 첫 번째 기능 행에서 같은 문제가 발생했다.

## Solution

`WhatsNewVisualAuditTests.tapHistoryItem`은 목록에서 상단 바까지 잘라낸 뒤 항목과 겹치는 부분을 구한다. 보이는 높이가 32pt 미만이면 짧게 끌고 정지한 뒤 영역을 다시 읽는다. 충분한 면적과 탭 가능 여부를 확인하고 목록 원점을 기준으로 보이는 부분의 가운데를 탭한다.

```swift
let target = item.frame.intersection(visible)
guard item.isHittable, target.height >= 32, target.width >= 32 else {
    XCTFail("History item outside the visible list")
    return
}
origin.withOffset(CGVector(dx: target.midX - list.minX, dy: target.midY - list.minY)).auditTap()
```

## Prevention

전용 Duo를 펼치고 `DUNEUITests/WhatsNewVisualAuditTests/testReleaseHistorySeparatesVersions`를 실행한다. 1.1.0이 접힌 후 1.0.0을 펼치고 상세의 버전, 돌아온 직후 펼침 상태, 접은 후 상태, 최신 목록 복귀를 각각 확인한다. 실패하면 이벤트 좌표를 같은 실행의 바 위치 및 탭 직후 화면과 대조한다.

## Lessons Learned

`isHittable`만으로 기본 탭 지점까지 보인다고 판단할 수 없다. 1.5.0 (1) 검증에서는 실행 전후 활성 화면이 LCD-1이었고 [1.0.0 상세](../../design/phone-design-map/actual/whats-new-1.5.0/open-S06-Historical-1.0.0-feature-detail.png)와 [접힌 목록](../../design/phone-design-map/actual/whats-new-1.5.0/open-S10-Collapsed-release-1.0.0.png)을 확인했다. 마지막에는 1.5.0의 공지 8개가 다시 표시됐다.
