---
topic: activity-ring-connection
date: 2026-12-27
status: approved
confidence: medium
related_solutions: [2026-12-26-activity-ring-history]
related_brainstorms: [2026-02-17-activity-tab-redesign]
---

# 활동 링 연결

## Context

A01 성취 기록 아래의 빈 카드에서 권한 요청 전과 빈 조회를 구분한다. 기존 링 기록과 배지 계산은 유지한다.

## Requirements and approach

활동 요약만 대상으로 HealthKit 요청 필요 여부를 확인한다. 전역 요청 완료 플래그를 쓰면 링만 연결한 사용자의 갱신이 막히므로 독립적으로 조회한다. 읽기 거부를 추정하지 않고 요청 전에는 테마 미리보기와 연결 버튼을, 요청 후 빈 조회에는 건강 앱 경로와 재확인 버튼을 표시한다. 나중에를 선택하면 안내를 접고 재진입할 수 있게 한다.

## Affected Files

- ActivityRingQuery.swift, BadgeUniverseModel.swift, ActivityRingHistory.swift의 요청 및 표시 상태
- ActivityRingRecordsView.swift, ActivityView.swift의 A01 카드와 복귀 갱신
- Shared/Resources/Localizable.xcstrings의 번역
- ActivityRingTests.swift, ActivityRingUITests.swift, ActivityRingFixture.swift
- 레이아웃 맵, 실제 화면 지도, 검증 기록

## Implementation Steps

1. 요청 조건과 빈 기록 분기를 모델에 추가하고 기존 단일 조회와 배지 저장을 재사용한다. 단위 검사로 상태 전환을 확인한다.
2. 카드에 미리보기, 접기, 설정 안내, 재조회, 지난 기록 및 오류 상태를 구현한다. 카탈로그 검사와 빌드를 실행한다.
3. 전용 시뮬레이터에서 실제 권한 시트와 복귀 후 조회를 확인하고 A01 상태별 화면을 캡처한다. 실제 기록이 없는 기기는 예시 기록으로 표시 경로를 별도 검증한다.

## Edge Cases and risks

권한 취소와 빈 조회에서 수치를 만들어 내지 않는다. 조회 중 중복 요청을 막고 설정에서 돌아올 때 다시 읽는다. 시뮬레이터에 활동 요약이 없을 수 있다. 이때 실제 권한과 예시 기록을 구분한다.

## Testing Strategy

- iOS 빌드와 ActivityRingTests, ActivityRingUITests의 연결·빈 기록·지난 기록 경로를 선택 실행한다.
- iPhone에서 요청 전, 시스템 시트, 허용 후 조회, 재실행, 접기와 복귀를 확인한다. iPad와 Duo 접힘·펼침의 영향받는 A01 화면을 확인한다. Watch는 해당 카드를 사용하지 않는다.
- 실행 로그, xcresult, 원본 PNG 및 접근성 값으로 확인한다. 실제 연결에 필요한 증거가 없으면 머지를 보류한다.
- 공지 대상은 기존 기능의 연결 안내 개선으로 분류한다.
