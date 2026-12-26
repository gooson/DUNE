---
tags: [healthkit, activity-summary, authorization, swiftui, uitest]
category: architecture
date: 2026-12-27
severity: important
related_files:
  - DUNE/Data/HealthKit/ActivityRingQuery.swift
  - DUNE/Presentation/Life/BadgeUniverseModel.swift
  - DUNE/Presentation/Activity/ActivityRingRecordsView.swift
  - DUNEUITests/Visual/ActivityRingUITests.swift
  - scripts/test-ui.sh
related_solutions:
  - 2026-12-26-activity-ring-history.md
---

# 활동 링의 첫 연결과 빈 조회 구분

## Problem

아직 권한을 요청하지 않은 기기에서도 HealthKit 요청 상태만으로는 첫 연결 화면을 결정하기 어려웠다. 실제 시뮬레이터에서 첫 진입에 빈 기록이 표시됐다. 서명하지 않은 UI 테스트 앱은 HealthKit 권한 없이 실행돼 시스템 시트를 표시하지 못했다.

## Solution

- A01에서 활동 요약만 읽도록 요청한다. 완료 여부를 별도 저장해 앱을 다시 열 때도 링을 조회한다. 다른 건강 데이터의 요청 완료 값은 바꾸지 않는다.
- 읽기 요청 여부는 허용 여부를 뜻하지 않는다. 빈 조회에는 건강 앱의 활동 읽기 경로와 재확인을 제공한다. 오늘만 비어 있으면 지난 기록과 주간 링을 보여준다.
- 조회 중 날짜나 읽기 조건이 달라지면 새로 조회한다. 기록이 있을 때만 날짜 링크를 제공한다. 강조색의 밝기에 따라 버튼 글자색을 선택한다.
- iOS 27.3의 한국어 권한 시트는 활동 요약을 ‘활동’으로 표시한다. 활동을 켜고 계속을 누른 뒤 읽기 기간을 선택한다. 전용 권한 selector는 시뮬레이터용 서명을 사용한다.

## Verification

iPhone 18 Pro와 iPhone Air에서 실제 권한 시트의 활동 읽기 스위치를 켜고 기록된 모든 데이터 및 향후 데이터를 선택해 허용했다. 두 기기에 활동 요약이 없어 재실행 후에도 빈 기록 안내가 표시됐다. 실제 운동 기록이 있는 개인 기기와 Apple Watch 동기화는 이 검증 범위 밖이다.

iPhone 18 Pro Max 7개, iPad Pro 13형 6개, Duo 접힘과 펼침 각 6개 경로를 예시 기록으로 확인했다. 수정 후 영향받은 13개 경로를 다시 검증했다. 최종 단위 검사 6개와 실행기 검사 57개가 통과했다. [A01 화면과 출처](../../design/phone-design-map/actual/activity-ring-connection-2026-12-27/index.html)

## Prevention

권한 테스트에서는 요청 전후 캡처와 스위치 값, 허용 후 화면, 재실행 결과를 함께 확인한다. 빈 기기에서 실제 건강 기록을 가정하지 않는다. 시스템 권한 시트가 뜨지 않으면 요청 시점의 HealthKit 로그와 시뮬레이터 서명을 확인한다.

기존 활동 링 기능의 연결 안내 개선으로 별도 새 기능 공지 대상에서 제외했다.
