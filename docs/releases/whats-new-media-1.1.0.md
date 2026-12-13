---
tags: [release, whats-new, capture, localization]
date: 2026-12-13
category: release
status: implemented
---

# DUNE 1.1.0 새 소식

1.0.0 출시 머지 `025f00754` 다음부터 2026-12-13에 확인한 원격 `main` `4e9cdf372`까지의 PR 121건을 대조했다. `git log --merges`로 first-parent 밖에서 유입된 PR도 찾아 #1048–#1168을 확인했다. 앱에는 46개 기능과 사진 79개 참조를 싣고, 이번 범위에서 달라진 32개를 최근 변경으로 표시한다. 대표는 수면과 운동 기록에 기반한 오늘의 에너지 추정이다. [1.1.0 카탈로그](../../DUNE/Data/Resources/whats-new/1.1.0.json) · [비교 내역](https://github.com/gooson/DUNE/compare/025f00754...4e9cdf372)

## 1.1.0에서 달라진 내용

- **오늘**에서 날짜를 선택해 지난 기록을 읽고 하루 타임라인을 열어요. 브리핑의 근거와 계획, 시간대별 스트레스와 운동, 기록을 바탕으로 계산한 에너지 잔량을 확인할 수 있어요.
- **운동**에서 기록과 계획을 한 달력으로 보고, 가능한 시간에 맞춰 운동을 찾을 수 있어요. 종목 메모와 운동 소감, 오늘 운동량의 권장 범위와 운동별 기여, 러닝 구간과 인터벌, 공유 이미지와 공개 항목을 확인해요. 운동을 시작할 때 Apple 건강 연결을 선택할 수 있어요.
- **기구 운동과 Watch**에서 호환 기구의 연결과 층수 출처, 강도 변경을 반영한 계단 층수 추정, 마지막 강도, 러닝머신 경사도와 세트 휴식을 확인해요. 지원하는 시계 페이스에서 DUNE을 열 수 있고, 조건을 충족하면 iPhone 헤드폰으로 러닝 안내를 들을 수 있어요.
- **웰니스**에서 지표의 측정 출처와 개인 범위, 지난 14일 기록의 신체 나이 베타와 계산 근거, 지난밤 수면과 오늘 밤 계획을 확인해요.
- **라이프**에서 물과 카페인, 이전 시각, 커피 즐겨찾기와 반 잔을 기록해요. 지난 습관 기록을 추가하고 습관과 수면 또는 컨디션의 기록을 비교할 수 있어요.
- **화면과 위젯**에 새 홈 화면 점수·운동 계획 위젯, 획득 배지와 개인 기록, 붉은 호흡·붉은 항적·정적을 가르는 손 테마가 들어갔어요. 새 소식에서 실제 화면 사진을 확대해 볼 수 있어요.

## 공지에 쓴 화면

기능별 단계·지원 기기·캡션·대체 텍스트는 카탈로그와 en·ko·ja 문자열에 연결한다. 아래 사진은 해당 기능 PR의 실제 시뮬레이터 화면이며 기록은 합성 자료를 사용했다. JPEG 품질 78, 최대 1400px로 축소했다. 에너지 카드의 시작 화면은 원본의 위에서 1985px부터 1206×420px 크기로 잘랐다. 영어 또는 한국어 원본 화면과 기기·상태·캡처 출처는 링크의 갤러리에 있다. 새 공지 자체의 T11·S05·S06 검증은 별도로 기록한다.

| 기능 | 통합 PR | 공지 이미지 원본 |
|---|---|---|
| `todayEnergy` · 하루 에너지 잔량 | [#1155](https://github.com/gooson/DUNE/pull/1155) [#1161](https://github.com/gooson/DUNE/pull/1161) | [t03-today-energy-calculated-preview.png](../design/phone-design-map/actual/today-energy-estimate-2026-12-13/iphone-18-pro/t03-today-energy-calculated-preview.png), [t28-today-energy-calculated-detail.png](../design/phone-design-map/actual/today-energy-estimate-2026-12-13/iphone-18-pro/t28-today-energy-calculated-detail.png) |
| `coffeeIntake` · 커피를 한 잔 단위로 기록 | [#1162](https://github.com/gooson/DUNE/pull/1162) [#1147](https://github.com/gooson/DUNE/pull/1147) | [iphone-add.png](../design/phone-design-map/actual/coffee-intake-2026-12-13/iphone-add.png), [watch-half.png](../design/phone-design-map/actual/coffee-intake-2026-12-13/watch-half.png) |
| `todayDateHistory` · 지난 날짜의 기록 다시 보기 | [#1095](https://github.com/gooson/DUNE/pull/1095) [#1160](https://github.com/gooson/DUNE/pull/1160) | [iphone-T20-calendar.png](../design/phone-design-map/actual/today-navigation-2026-12-13/iphone-T20-calendar.png), [iphone-T21-history.png](../design/phone-design-map/actual/today-navigation-2026-12-13/iphone-T21-history.png) |
| `todayDailyBrief` · 오늘의 브리핑과 근거 | [#1115](https://github.com/gooson/DUNE/pull/1115) [#1134](https://github.com/gooson/DUNE/pull/1134) | [T22-today-brief-evidence.png](../design/phone-design-map/actual/today-brief-2026-12-06/iphone/T22-today-brief-evidence.png) |
| `dailyWorkoutLoad` · 오늘의 운동량 확인 | [#1138](https://github.com/gooson/DUNE/pull/1138) | [evidence.png](../design/phone-design-map/actual/today-workout-load-2026-12-12/iphone/evidence.png), [contributions.png](../design/phone-design-map/actual/today-workout-load-2026-12-12/iphone/contributions.png) |
| `workoutCalendar` · 달력에서 계획과 운동 기록 확인 | [#1105](https://github.com/gooson/DUNE/pull/1105) [#1134](https://github.com/gooson/DUNE/pull/1134) | [calendar.png](../design/phone-design-map/actual/recent-screen-redesign-2026-12-07/iphone/calendar.png) |
| `workoutNotes` · 운동 메모와 소감 남기기 | [#1108](https://github.com/gooson/DUNE/pull/1108) | [iphone-18-pro-w06-saved-reusable-note.png](../design/phone-design-map/actual/workout-notes-2026-12-05/iphone-18-pro-w06-saved-reusable-note.png), [iphone-18-pro-w27-saved-exercise-note-and-separate-reflection.png](../design/phone-design-map/actual/workout-notes-2026-12-05/iphone-18-pro-w27-saved-exercise-note-and-separate-reflection.png) |
| `workoutMenuUpdates` · 운동을 찾아 준비하기 | [#1059](https://github.com/gooson/DUNE/pull/1059) [#1134](https://github.com/gooson/DUNE/pull/1134) | [menu.png](../design/phone-design-map/actual/recent-screen-redesign-2026-12-07/iphone/menu.png), [watch-native-preview.png](../design/phone-design-map/actual/workout-menu-flow-2026-12-03/images/watch-native-preview.png) |
| `cardioSegments` · 러닝 구간과 인터벌 확인 | [#1094](https://github.com/gooson/DUNE/pull/1094) | [W28-iphone-running-splits.png](../design/phone-design-map/actual/cardio-details-2026-12-05/W28-iphone-running-splits.png) |
| `workoutHealthAccess` · 운동을 시작할 때 Apple 건강 연결 | [#1140](https://github.com/gooson/DUNE/pull/1140) | [W05-iphone-strength-connection.png](../design/phone-design-map/actual/workout-health-access-2026-12-12/W05-iphone-strength-connection.png) |
| `vitalSources` · 활력 지표의 출처와 내 평소 범위 | [#1104](https://github.com/gooson/DUNE/pull/1104) [#1134](https://github.com/gooson/DUNE/pull/1134) | [H01-vital-source-HRV-current-sources.png](../design/phone-design-map/actual/wellness-vital-source-2026-12-05/iphone/H01-vital-source-HRV-current-sources.png), [H01-vital-source-HRV-current-range.png](../design/phone-design-map/actual/wellness-vital-source-2026-12-05/iphone/H01-vital-source-HRV-current-range.png) |
| `wellnessRecordCoverage` · 웰니스 기록 범위 확인 | [#1141](https://github.com/gooson/DUNE/pull/1141) | [iPhone-h16-sleep-detail.png](../design/phone-design-map/actual/wellness-record-coverage-2026-12-12/iPhone-h16-sleep-detail.png) |
| `habitPastRecords` · 지난 습관 기록 채우기 | [#1109](https://github.com/gooson/DUNE/pull/1109) | [L09-iphone-past-total.png](../design/phone-design-map/actual/life-journal-2026-12-05/L09-iphone-past-total.png) |
| `habitComparison` · 습관과 수면·컨디션 비교 | [#1116](https://github.com/gooson/DUNE/pull/1116) [#1134](https://github.com/gooson/DUNE/pull/1134) | [comparison-ready.png](../design/phone-design-map/actual/recent-screen-redesign-2026-12-07/iphone/comparison-ready.png) |
| `watchComplication` · 시계 페이스에서 DUNE 열기 | [#1050](https://github.com/gooson/DUNE/pull/1050) [#1055](https://github.com/gooson/DUNE/pull/1055) | [WC02.png](../design/phone-design-map/actual/watch-face-complication/WC02.png) |
| `watchRunningAudio` · iPhone 헤드폰으로 듣는 러닝 안내 | [#1145](https://github.com/gooson/DUNE/pull/1145) | [C14-watch-running-active.png](../design/phone-design-map/actual/workout-health-access-2026-12-12/C14-watch-running-active.png) |
| `maritimeThemes` · 바다를 담은 두 가지 테마 | [#1049](https://github.com/gooson/DUNE/pull/1049) | [T03.png](../design/phone-design-map/actual/maritime-theme-2026-12-01/iphone/crimsonWake/light/T03.png), [T03.png](../design/phone-design-map/actual/maritime-theme-2026-12-01/iphone/quietHand/light/T03.png) |
| `recentScreenUpdates` · 기록 상세와 새 소식의 화면 개선 | [#1134](https://github.com/gooson/DUNE/pull/1134) [#1144](https://github.com/gooson/DUNE/pull/1144) [#1157](https://github.com/gooson/DUNE/pull/1157) | [sleep-gap.png](../design/phone-design-map/actual/recent-screen-redesign-2026-12-07/iphone/sleep-gap.png), [phone-S06-body-age.png](../design/phone-design-map/actual/whats-new-1.0.1/phone-S06-body-age.png) |
| `stairFloorEstimate` · 운동 강도를 반영한 계단 층수 | [#1136](https://github.com/gooson/DUNE/pull/1136) [#1163](https://github.com/gooson/DUNE/pull/1163) [#1055](https://github.com/gooson/DUNE/pull/1055) | [iphone-w28-estimate.png](../design/phone-design-map/actual/stair-level-floors-2026-12-13/iphone-w28-estimate.png), [watch-f07-estimate.png](../design/phone-design-map/actual/stair-level-floors-2026-12-13/watch-f07-estimate.png) |
| `widgets` · 새로워진 홈 화면 위젯 | [#1053](https://github.com/gooson/DUNE/pull/1053) | [iphone-score-medium.png](../design/phone-design-map/actual/home-screen-widgets-2026-12-01/iphone-score-medium.png), [iphone-plan-medium.png](../design/phone-design-map/actual/home-screen-widgets-2026-12-01/iphone-plan-medium.png) |
| `notifications` · 알림함에서 획득한 배지 열기 | [#1137](https://github.com/gooson/DUNE/pull/1137) [#1144](https://github.com/gooson/DUNE/pull/1144) [#1157](https://github.com/gooson/DUNE/pull/1157) | [iphone.png](../design/phone-design-map/actual/badge-reveal-2026-12-12/images/iphone.png) |
| `treadmillIncline` · 한눈에 보는 트레드밀 경사도 | [#1051](https://github.com/gooson/DUNE/pull/1051) | [watch-46-C14.png](../design/phone-design-map/actual/watch-incline-compact-2026-12-01/watch-46-C14.png), [watch-46-C15.png](../design/phone-design-map/actual/watch-incline-compact-2026-12-01/watch-46-C15.png) |
| `equipmentFloors` · 연결된 운동 기구의 층수 기록 | [#1139](https://github.com/gooson/DUNE/pull/1139) [#1154](https://github.com/gooson/DUNE/pull/1154) [#1163](https://github.com/gooson/DUNE/pull/1163) | [iphone-w23-discovered.png](../design/phone-design-map/actual/gym-equipment-live-2026-12-13/iphone-w23-discovered.png), [iphone-w28-floor-saved.png](../design/phone-design-map/actual/gym-equipment-live-2026-12-13/iphone-w28-floor-saved.png) |
| `life-quick-water` · 수분 빠른 기록과 목표 | [#1147](https://github.com/gooson/DUNE/pull/1147) [#1152](https://github.com/gooson/DUNE/pull/1152) | [1.0.1 수분 기록 원본](whats-new-media-1.0.1.md#사진-출처) |
| `nightlySleepPlan` · 지난밤 수면과 오늘 밤 계획 | [#1148](https://github.com/gooson/DUNE/pull/1148) | [1.0.1 수면 원본](whats-new-media-1.0.1.md#사진-출처) |
| `bodyAgeBeta` · 신체 나이 베타, 14일 추정과 계산 근거 | [#1141](https://github.com/gooson/DUNE/pull/1141) [#1151](https://github.com/gooson/DUNE/pull/1151) [#1153](https://github.com/gooson/DUNE/pull/1153) [#1158](https://github.com/gooson/DUNE/pull/1158) [#1159](https://github.com/gooson/DUNE/pull/1159) | [1.0.1 신체 나이 원본](whats-new-media-1.0.1.md#사진-출처), [Mac의 계산 근거](../design/phone-design-map/actual/wellness-body-age-sources-2026-12-13/Mac-h15-method-ready.png) |
| `stressContext` · 시간대별 스트레스와 운동 | [#1149](https://github.com/gooson/DUNE/pull/1149) | [1.0.1 스트레스 원본](whats-new-media-1.0.1.md#사진-출처) |
| `workoutShareCard` · 공유 카드와 위치·심박수 공개 범위 | [#1146](https://github.com/gooson/DUNE/pull/1146) | [1.0.1 공유 카드 원본](whats-new-media-1.0.1.md#사진-출처) |
| `caffeineHistory` · 이전 시간의 카페인 기록 | [#1147](https://github.com/gooson/DUNE/pull/1147) | [1.0.1 카페인 원본](whats-new-media-1.0.1.md#사진-출처) |
| `watchRestAdjustment` · Watch 세트 휴식 시간 조절 | [#1133](https://github.com/gooson/DUNE/pull/1133) | [1.0.0 Watch 휴식 원본](whats-new-media-1.0.0.md) |
| `dayTimeline` · 날짜별 타임라인 | [#1117](https://github.com/gooson/DUNE/pull/1117) [#1134](https://github.com/gooson/DUNE/pull/1134) | [1.0.0 타임라인 원본](whats-new-media-1.0.0.md) |
| `redBreathTheme` · 붉은 호흡 테마 | [#1135](https://github.com/gooson/DUNE/pull/1135) | [1.0.0 사진 및 기존 원화 영상](whats-new-media-1.0.0.md) |

### 실기기에서 확인할 동작

- Watch 러닝 거리 안내의 iPhone 헤드폰 경로는 Watch 운동 화면으로 시작 위치를 안내한다. 실제 페어링된 기기에서 헤드폰 재생과 음악 음량 복귀는 별도 확인 대상이다. [러닝 음성 경로](../solutions/architecture/2026-12-12-watch-running-iphone-headphones.md)
- 커피·수분 저장 화면은 시뮬레이터의 로컬 기록이다. 두 기기의 앱이 새 데이터 형식을 지원해야 하며, 실기기의 오프라인 전송 후 수신은 별도 확인 대상이다. [커피 확인 범위](../solutions/architecture/2026-12-13-coffee-intake.md)
- 운동 기구의 연결·단절·층수 화면은 합성 기구 수신값을 썼다. 호환 실물 기구 연결과 계측은 별도 확인 대상이다. [운동 기구 캡처](../design/phone-design-map/actual/gym-equipment-live-2026-12-13/index.html)

## 릴리스 범위 확인

| 변경 유형 | 범위와 반영 |
|---|---|
| 사용자 동작과 화면 | 위 카탈로그와 PR–화면 대응표에 반영했다. 1.0.1의 공개 버전과 이전 기능 ID도 조회할 수 있다. |
| 앱 용량과 정리 | #1052의 미리보기 에셋 경량화는 배포 패키지 변경이다. #1150의 개발 스냅샷 정리와 함께 릴리스 기록에 남겼다. |
| 저장소·검증 인프라 | #1048, #1054, #1056–#1058, #1060–#1093, #1096–#1103, #1106–#1107, #1110–#1114, #1118–#1132, #1142–#1143, #1156, #1164–#1168은 CI, 리포트, 개발 세션, 시뮬레이터, 작업·출시 자동화의 변경이다. |
| 직접 커밋 | 1.0.1 생성 프로젝트 버전과 문자열 동기화 커밋을 확인했다. 카탈로그는 정식 소스 버전과 번들된 1.1.0 리소스를 함께 갱신한다. |

새 소식은 **오늘 → 알림 → 새 소식**에서 열 수 있다. 설정의 앱 정보에서도 같은 알림함으로 들어간다.

## 1.1.0 검증

- 앱·위젯·Watch 앱·Watch 위젯의 설치 번들에서 `1.1.0 (1)`을 읽었다. 버전별 JSON과 인덱스, 세 언어 번역, 앱에 번들된 사진과 영상, 이전 버전의 조회와 읽음 처리에 관한 단위 검사 14건이 통과했다.
- iPhone 일반 글씨, iPhone 최대 글씨, iPad, Duo 선택 UI 검사 4건이 통과했다. 최대 글씨의 첫 실행에서 XCTest가 긴 요약을 식별자로 받지 못해 레이블 조건으로 수정하고 해당 검사만 다시 실행했다.
- Duo는 두 자세에서 알림함·목록·상세를 열고, 접힘 복귀 뒤 뒤로 가기와 펼침 상태의 읽은 공지를 확인했다. 공식 디스플레이 조회에서 접힘의 1번, 펼침의 3번 패널이 활성으로 바뀌었다. [실제 화면 14장](../design/phone-design-map/actual/whats-new-1.1.0/index.html) · [캡처 출처](../design/phone-design-map/actual/whats-new-1.1.0/capture-index.json)
