---
tags: [morning-briefing, check-in, snapshot, healthkit, usernotifications, swiftui, physical-device, localization]
category: architecture
date: 2026-12-23
severity: important
related_files:
  - DUNE/Data/Persistence/BriefingArchiveStore.swift
  - DUNE/Domain/Models/BriefingSnapshot.swift
  - DUNE/Data/Persistence/CheckInStore.swift
  - DUNE/Data/Services/CheckInNotificationScheduler.swift
  - DUNE/Presentation/Dashboard/BriefingArchiveView.swift
  - DUNE/Presentation/Dashboard/CheckInView.swift
  - DUNEUITests/Full/BriefingCheckInUITests.swift
related_solutions: [2026-12-06-today-brief-selected-day-evidence, 2026-11-02-morning-briefing-native-layout-and-compact-toolbar, 2026-09-27-habit-reminder-delivery]
---

# 브리핑 원문 보관과 예약 체크인

## Problem

아침 브리핑의 열람일은 저장됐지만 표시한 원문과 당시 측정값을 다시 조회할 수 없었다. 과거 Today를 열면 현재 시점의 HealthKit 결과가 나타나므로 나중에 수신한 자료를 과거 브리핑의 원문으로 혼동할 수 있었다. 사용자가 운동과 습관 기록을 읽어보고 자신의 회고를 남기는 별도 체크인 경로도 필요했다.

## Solution

| 변경 | 동작 |
|---|---|
| `BriefingArchiveStore`, `BriefingSnapshot` | 최초 열람 시점의 원문 섹션과 표시값을 같은 날짜에 한 번 원자적으로 저장해 보관한다. 날짜와 시간대 및 생성 시각을 보존한다. |
| `BriefingEvidenceLoader`, `BriefingArchiveView` | 선택일의 현재 HealthKit 측정을 분리해서 조회한다. 당시와 같은 기준인 측정만 비교하고 시각·수신 근거를 확인한 출처만 당시 원문에 덧붙인다. 미수신, 과거 보관 없음, 조회 실패를 구분한다. |
| `CheckInStore`, `CheckInView` | 날짜별 완료·건너뜀·선택적 회고를 원자적으로 보관한다. 운동 기록과 Life 목표의 실제 진행 상태는 기존 조회·계산을 사용한다. 설정 저장·취소와 회고 재편집의 경로가 분리되어 있다. |
| `CheckInNotificationScheduler` | 반복 로컬 알림을 고유 identifier로 등록한다. 운영체제 pending request의 시각·요일·route를 검증해 예약됨을 표시하며, 설정 해제 시 해당 request를 제거한다. |
| `TodayBriefingCheckInCard`, `ContentView` | Today와 날짜별 기록, 아침 브리핑 상단에서 보관함에 접근하고, 체크인 알림은 Today 경로로 연결한다. |

두 store 모두 main actor에서 버전 명시 Codable 상태를 Application Support의 보호된 파일에 원자적 쓰기로 저장한다. 읽기 실패는 기존 파일의 덮어쓰기를 차단한다. 원문 저장 직후 별도의 비동기 근거 조회를 시작하므로 원본 HealthKit 조회의 취소가 원문 유실로 연결되지 않는다. HRV 일평균 또는 날짜 미확정 안정시 심박이 최신 단일 측정과 비교되는 경우는 비교 불가로 표시한다.

체크인 반복 알림은 OS가 매일 또는 매주 직접 실행한다. 예정 시각 전에 회고를 끝내더라도 그날 이미 예약된 반복 알림이 도착할 수 있음을 결과 화면에 안내한다. 보관 파일과 체크인 기록은 기기별 로컬 저장이며 별도 CloudKit 스키마는 추가하지 않았다.

## Prevention

- 실제 첫 열람 시 받은 원문을 고정하고, 측정 출처의 수신 시각을 검증할 수 있는 경우에만 원본에 추가한다. 동일 값이라는 사실만으로 원본 출처를 추론하지 않는다.
- 알림은 예상 시각과 OS pending read-back을 분리하고 UI에서 권한 거절, 저장 실패, 예약 불가를 표현한다.
- 실제 기기 QA는 고유 앱 bundle, 별도 저장소 및 App Group/CloudKit entitlement 없는 DEBUG 구성으로만 실행한다. 앱의 Nearby 운동 전송은 CloudKit 미초기화에 의존하므로 이 격리 실행에서만 끈다.
- 시간 휠은 12/24시간 지역에 따라 다른 레이블이 나온다. 공통 두 자리 값으로 선택하고 실제 화면에서 저장된 trigger와 다시 읽은 설정을 단언한다.
- iPhone에서는 스크롤 하단 설정 저장 버튼이 떠 있는 탭바에 가려지는 실패가 발생했다. 상단 네이티브 취소·저장 toolbar와 시간 Picker 레이블 재배치로 수정하고 실패한 3개 테스트와 화면 캡처를 다시 실행했다.

- Final PR 리뷰에서 visionOS 대상으로 iOS 전용 알림 route가 컴파일되는 문제를 발견했다. 기존 자세 측정 scheduler와 같은 플랫폼 조건(`#if !os(visionOS)`)을 적용했다.
- 체크인 일정은 앱 활성화·현지 날짜·시간대 변경 때 기준일을 다시 결정하고 이전 비동기 결과를 취소/폐기한다. 상세 진입 시 해당 날짜의 근거를 새로 조회한다.

## Verification

- 집중 유닛 테스트 96개 / 7 suites 통과. 원문 불변성과 출처, 설정·저장 실패, 알림 route, 선택일 근거 검증을 포함한다. `briefing-unit.xcresult`, app source `4e9f66c77`.
- 물리 iPad Pro 13형(M4)에서 19개 고유 XCTest 케이스 통과(18개 기능 + 1개 캡처). 세 실행을 합산했고 실패한 시간 휠 케이스를 수정 후 재실행했다. `dune-briefing-physical-ipad-retry-one.xcresult`, `dune-briefing-physical-ipad-remaining.xcresult`, `dune-briefing-physical-ipad-picker-retry.xcresult`.
- iPhone 18 Pro Max 전용 시뮬레이터에서 8개 고유 케이스 통과. 최초 5개 통과, 탭바/Picker 수정 후 기존 실패 3개와 디자인 캡처 통과. app source `c39cf728b`와 `855ea0b8f`.
- 최종 PR 정적 재검토에서 P1/P2 두 건의 수정 완료를 확인했다. visionOS SDK에서 해당 조건부 파일의 typecheck를 통과했다. visionOS 전체 앱 빌드는 미실행.
- 상단 toolbar 및 현지 날짜 수정 후 실제 iPad의 격리 QA 앱 빌드에 성공했다. `855ea0b8f`에서 네이티브 캡처와 실제 알림 pending read-back 2개를, `4e3f21d38`에서 회고 취소와 네이티브 캡처 2개를 재실행해 모두 통과했다. 마지막 실제 기기의 8개 캡처를 보존했다. 자정을 넘기는 시스템 시각 변경 자체는 미실행이며 코드 경로 및 현재 날짜의 회고 진입/취소를 검증했다.
- 합성 기록과 별도 QA 앱에서 실제 기기 예약·변경·해제 및 기기 재열람을 검증했다. 실제 시스템 알림 배너 도착과 탭, 실제 개인 건강 자료, Duo와 다른 화면 크기는 미검증이다.
- 전역 디자인맵 생성기의 presentation audit는 기존 main에서도 누락된 20개 타깃으로 실패하며 새 T30–T36 등록과 개별 캡처 매칭을 확인했다.

[실제 네이티브 화면과 캡처 manifest](../../design/phone-design-map/actual/briefing-checkin-2026-12-23/index.html) · [구현 계획](../../plans/2026-12-23-briefing-archive-checkin.md)

## Lessons Learned

사용자가 본 순간의 브리핑에는 당시 표시된 데이터와 렌더링된 섹션이 함께 있어야 한다. 현재 데이터의 정정은 원문을 고치지 않고 근거 화면에 드러낸다. 로컬 알림의 실제 nextTriggerDate와 지속 저장된 체크인 상태는 서로 독립적으로 확인해야 한다. 네이티브 화면 캡처에서 화면 하단 콘텐츠가 가리는 문제를 발견하면 해당 동작을 실제 탭하고 저장 여부까지 확인한다.

## 기능 공지

새로운 기능 공지 대상. Today에서 **지난 브리핑**을 열어 처음 본 브리핑과 현재 측정값을 비교할 수 있다. Today의 **체크인**에서 매일 또는 매주 알림 시간을 정하고, 오늘 운동과 생활 습관을 돌아본 뒤 선택한 회고를 저장할 수 있다. 위 링크에 실제 한국어 화면을 보존했다.

## Astra 체크인 내비게이션 후속 수정

사용자 화면 검토에서 T34의 시스템 push에 취소 버튼이 표시되고, T35의 하단 버튼이 떠 있는 탭바와 겹치며 T36의 완료가 뒤로가기와 같은 역할을 한다는 문제가 확인됐다. T34와 T35는 시스템 뒤로가기 및 상단 저장으로 통일했다. 최초 작성의 건너뛰기는 회고 카드 내부 보조 행으로 이동했다. 기존 체크인의 회고 편집은 별도의 push로 열리며 시스템 뒤로가기는 기존 결과를 보존하고 저장 성공은 한 단계 pop한다. 신규 회고 저장·건너뛰기는 현재 화면을 결과로 바꾸며 결과의 시스템 뒤로가기는 일정으로 복귀한다.

Astra의 후속 소스 검토에서 열린 P1/P2는 없었다. `9b1d9e1d7`에서 전용 iPhone 18 Pro Max 시뮬레이터 6개 및 전용 iPad Pro 13형(M5) 시뮬레이터 1개 UI 테스트가 통과했다. 새 네이티브 캡처 8장을 [실제 화면과 manifest](../../design/phone-design-map/actual/briefing-checkin-2026-12-23/index.html)에 보존했다. 물리 기기에서 이 후속 UI 수정은 재실행하지 않았으며 최초 물리 iPad 증거는 구분해 보존한다.
