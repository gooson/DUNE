---
tags: [today, life, swiftdata, swiftui, date-routing, quick-record]
category: architecture
date: 2026-12-18
severity: important
related_files:
  - DUNE/Presentation/Dashboard/Components/QuickActionsRow.swift
  - DUNE/Presentation/Dashboard/DashboardView.swift
  - DUNE/Presentation/Dashboard/TodayHistoryView.swift
  - DUNE/Presentation/Life/LifeQuickRecordSheet.swift
  - DUNE/Presentation/Life/LifeView.swift
related_solutions:
  - 2026-10-14-ios27-app-intents-swiftdata-routing.md
---

# Today에서 고정 습관을 선택일에 기록하기

## 문제

Today에서 수동 습관을 입력하기 위해 Life로 탭을 바꾸고 날짜를 다시 맞춰야 했다. 기존 Life 입력은 모델 변경 직후 시트를 닫는 경로라, Today에 저장 확인을 표시하려면 로컬 영속 저장까지 확인해야 했다.

첫 네이티브 검사에서 수평 캡슐을 감싼 그룹의 접근성 ID가 개별 버튼에 적용됐다. 과거 날짜의 입력이 영속 저장된 뒤 히스토리 뷰가 재생성되면서 그 뷰에 저장한 확인 정보도 사라졌다. 날짜 입력의 AX 래퍼에는 날짜 값이 직접 노출되지 않았지만 상단 제목에는 사용자가 읽는 날짜가 표시됐다.

## 해결

| 경로 | 적용 |
|---|---|
| Today 빠른 행동 | Life와 같은 고정 ID와 적격성을 읽고, 습관과 조회일을 기존 빠른 기록 시트에 전달한다. 체중·수면은 오늘 행에서 기존 동작을 사용한다. 과거 습관은 조회일 바로 아래에서 연다. |
| 접근성 | 캡슐 묶음을 자식을 포함하는 접근성 컨테이너로 만들고 각 버튼 ID를 유지한다. 좁은 폭은 줄바꿈하고 접근성 글씨 크기에서는 세로로 쌓는다. |
| 저장 | 읽는 날짜와 습관으로 기존 수동 기록을 조회한다. 치환은 같은 컨텍스트에서 저장이 끝난 뒤 확인한다. 저장 오류는 이번 치환을 롤백하고 초안을 보존한다. 날짜의 기존 기록이 바뀌면 다시 불러온다. |
| 확인 | Today의 확인 상태는 갱신될 수 있는 날짜별 뷰보다 상위의 Today에 둔다. 값과 상태는 현재 기록과 맞는 동안 표시하고, 이름과 단위는 현재 습관을 사용한다. 기록 열기는 실제 저장한 날짜와 습관으로 다시 조회한다. |

## 재발 방지

- SwiftUI 커스텀 레이아웃에 그룹 ID를 줄 때 하위 각 버튼의 ID를 실제 접근성 트리에서 확인한다.
- 변경 감지로 재생성되는 읽기 화면에서 쓰기 확인을 제공할 때 확인 상태의 수명을 화면의 상위 문맥에 맞춘다.
- 과거 날짜 저장 테스트에서는 표시 날짜, 기존 합계, 새 합계, 같은 날짜의 재열기를 한 흐름에서 확인한다. 이때 실제 읽는 날짜 텍스트를 확인한다.
- 저장 테스트에서 실제 오류를 주입해 기존 값이 보존되고 같은 절대 합계가 한 번만 적용되는지 확인한다.

## 검증과 공지

단위 테스트 `LifeLogReplacementTests`에서 기존 값 보호와 재시도를 확인했다. iPhone 7개, iPad 2개, Duo 접힘·펼침 각 1개의 네이티브 테스트로 합성 기록을 확인했다. [실제 화면과 촬영 정보](../../design/phone-design-map/actual/today-life-quick-record-2026-12-18/index.html) [배치와 상태 계약](../../design/layout-map/life-quick-record-t03-l01.md)

공지 후보 제목은 ‘Today에서 바로 습관 기록’이다. Life의 ‘빠른 기록 → 고정 편집’에서 습관을 고르면 Today에서 누르고 기록할 수 있다. 과거 날짜에서는 조회일 바로 아래에서 기록한다. 공지에는 실제 진입·저장 확인 캡처를 사용한다. 대상 릴리스 버전이 정해진 뒤 버전 카탈로그에 등록한다.
