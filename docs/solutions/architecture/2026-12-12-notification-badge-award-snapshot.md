---
tags: [workout-rewards, personal-records, notification-routing, badge, snapshot, Codable]
category: architecture
date: 2026-12-12
status: implemented
severity: important
related_files:
  - DUNE/Data/Persistence/PersonalRecordStore.swift
  - DUNE/Domain/Models/NotificationInboxItem.swift
  - DUNE/Domain/UseCases/EvaluateHealthInsightUseCase.swift
  - DUNE/Presentation/Dashboard/NotificationHubView.swift
  - DUNE/Presentation/Dashboard/WorkoutBadgeRevealView.swift
related_solutions:
  - 2026-03-08-notification-hub-local-push-for-rewards.md
  - 2026-03-29-badge-unlock-logic-connection.md
---

# 보상 알림에서 획득한 배지 표시

## 문제

배지 알림에는 현지화된 설명과 개인 기록 목적지가 저장됐다. 동일 운동으로 배지를 여러 개 획득해도 설명에는 종류별 데이터가 없었다. 현재 최고 기록을 다시 읽으면 같은 종류의 기록을 이후에 갱신한 경우 당시 수치가 바뀐다.

## 해결

| 파일 | 동작 |
|---|---|
| `PersonalRecordStore.swift` | 실제 배지 키를 추가하는 시점에 해당 운동과 기록 종류·값의 스냅샷을 함께 생성한다. |
| `EvaluateHealthInsightUseCase.swift` | 배지 이벤트를 대표 이벤트로 선택했을 때만 기존 개인 기록 경로에 스냅샷을 넣는다. 운동 한 건당 알림 수와 레벨 상승 우선순위를 유지한다. |
| `NotificationInboxItem.swift` | 배지 필드를 독립적으로 읽고 표시 가능 범위를 확인한다. 해석할 수 없는 배지 필드는 비워도 알림과 원래 목적지는 유지한다. |
| `ContentView.swift`, `NotificationHubView.swift` | 저장된 배지 정보가 있는 시스템 응답을 요청한 알림 행으로 전달한다. 알림함에서는 `openLocally` 후 배지를 열고, 개인 기록을 선택하면 전체 화면이 닫힌 뒤 T16을 탐색 스택에 추가한다. |
| `WorkoutBadgeRevealView.swift` | 스냅샷을 현재 앱 언어로 표시하고, 여러 배지는 한 장씩 넘긴다. 메달은 한 번 회전하고, 동작 줄이기에서는 최종 장면을 곧바로 표시한다. |

시스템 알림 전달 정보에는 기존 항목 ID와 경로 종류만 둔다. 시스템 응답은 저장된 항목 ID로 배지를 가져오며, 저장 항목이 없거나 구버전 알림에 배지 식별 정보가 없으면 기존 개인 기록으로 이동한다.

## 재발 방지

- 저장된 알림 문구의 배지 수나 현재 최고 기록을 배지 스냅샷으로 사용하지 않는다. 보상 평가의 실제 결과로 UI 시드를 만들고 저장·재로딩 후 실제 획득 종류와 당시 값을 검증한다.
- 선택적 표시 필드가 깨져도 구버전 경로와 무관한 알림은 열려야 한다. 숫자 표시기의 정수 변환 범위와 알림함 저장 배열을 함께 검사한다.
- 전체 화면을 닫기 전에 부모 탐색 스택을 바꾸지 않는다. 알림함 직접 탭과 시스템 응답을 같은 화면 흐름으로 테스트한다.

## 학습

배지 획득 당시의 사실과 표시 언어는 수명이 다르다. 스냅샷에는 운동 종목·단위가 정해진 값과 종류를 저장하고, 화면을 열 때 현재 언어와 앱의 기존 기록 포맷을 적용하면 번역 변경과 이후 기록 갱신이 이전 알림의 의미를 바꾸지 않는다.

## 검증

iOS 단위 67건, iPhone UI 6개 고유 시나리오, iPad UI 1건, Duo UI 1건이 통과했다. iPhone의 일반 동작과 동작 줄이기는 기기 설정을 확인한 뒤 각각 재실행했다. Duo는 접힘·펼침의 활성 디스플레이, 네이티브 캡처, 접근성 계층으로 확인했다. [실제 화면과 캡처 출처](../../design/phone-design-map/actual/badge-reveal-2026-12-12/index.html)에 흐름별 캡처와 앞선 실행에서 발생한 실패를 보존했다.
