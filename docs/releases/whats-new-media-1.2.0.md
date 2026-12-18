---
tags: [release, whats-new, capture, localization]
date: 2026-12-18
category: release
status: draft
---

# DUNE 1.2.0 새 소식

앱에서는 **오늘 → 알림 → 새 소식**에서 열어요. 오늘 인사이트를 대표로 표시하고, 이번 버전에서 바뀐 기능 12개를 소개해요. 이전 버전을 열면 1.1.0(1.0.1 공지 포함)과 1.0.0의 지난 공지를 펼쳐 볼 수 있어요.

## App Store 새 소식

### 한국어

- 오늘 인사이트에서 시간대에 맞는 수면·활동 요약을 보고, 24시간 타임라인에서 하루 기록을 살펴봐요.
- 라이프에서 고정한 습관을 오늘 탭에서 바로 기록해요. 지난 날짜의 기록도 추가하거나 수정할 수 있어요.
- 근육 지도에서 부위별 회복 추정치와 운동 세트를, 훈련 준비도에서 점수에 반영된 기록을 확인해요.
- 웰니스에서 날짜별 측정값과 출처를 확인하고, 신체 나이(베타)의 추정 근거를 살펴봐요. 야간 HRV가 평소보다 낮은 상태가 이어지면 알림을 받을 수 있어요.
- Apple Watch 홈에서 운동을 바로 시작하고 물이나 커피를 기록해요.
- 탭을 원하는 순서로 정리하고 밝은 모드와 어두운 모드에서 테마를 미리 봐요. 점수와 습관 요약은 테마를 담은 이미지로 공유할 수 있어요.

### English

- See sleep and activity summaries that change throughout the day in Today Insight, and explore your records on a 24-hour timeline.
- Log habits you’ve pinned from Life directly in Today. You can also add or edit records for earlier dates.
- Check estimated recovery by muscle and review recorded sets in Muscle Map. In Training Readiness, see the measurements behind your score.
- Explore dated readings and their sources in Wellness, and review the evidence behind Body Age (Beta). You can receive an alert when overnight HRV stays below your usual range.
- Start a workout or log water or coffee from Apple Watch Home.
- Arrange your tabs, compare themes in light and dark, and share scores or habit summaries as themed images.

### 日本語

- 「今日のインサイト」で時間帯に合った睡眠や活動の概要を確認し、24時間のタイムラインで1日の記録を振り返れます。
- 「ライフ」で固定した習慣を「今日」から記録できます。過去の日付の記録も追加・編集できます。
- 筋肉マップで部位ごとの回復の推定値やセットの記録を確認できます。トレーニング準備度では、スコアに使った測定値を確認できます。
- 「ウェルネス」で日付別の測定値や記録元、身体年齢（ベータ）の推定根拠を確認できます。夜間のHRVが普段の範囲を下回る状態が続くと、通知を受け取れます。
- Apple Watchのホームからワークアウトを開始し、水分やコーヒーを記録できます。
- タブを並べ替え、テーマをライトとダークで比較できます。スコアや習慣の概要はテーマ付きの画像として共有できます。

## 앱 공지에 사용한 화면

1.1.1 출시 커밋 `432b34704` 이후 `d4506d5a5`까지의 병합 이력을 확인했다. 공지 사진은 해당 기능을 통합할 때 합성 기록으로 촬영한 실제 시뮬레이터 PNG에서 가져왔다. 전체 프레임을 유지해 긴 변 최대 1400px, JPEG 품질 82로 변환했다. 각 원본 디렉터리의 갤러리에 기기·상태·검증 출처가 있다. [변경 범위](https://github.com/gooson/DUNE/compare/432b34704...d4506d5a5) · [1.2.0 카탈로그](../../DUNE/Data/Resources/whats-new/1.2.0.json)

| 공지 | 통합 PR | 원본 화면 |
|---|---|---|
| 오늘 인사이트 · `todayDailyBrief` | [#1178](https://github.com/gooson/DUNE/pull/1178) · [#1181](https://github.com/gooson/DUNE/pull/1181) · [#1184](https://github.com/gooson/DUNE/pull/1184) | [T03 저녁 요약](../design/phone-design-map/actual/today-visual-insight-timeline-2026-12-18/iphone/t03-today-visual-recorded-2035-light-insight.png) · [T22 측정 근거](../design/phone-design-map/actual/today-visual-insight-timeline-2026-12-18/iphone/t22-today-visual-recorded-2035-light-evidence.png) |
| 하루 타임라인 · `dayTimeline` | [#1184](https://github.com/gooson/DUNE/pull/1184) | [T03 타임라인 미리보기](../design/phone-design-map/actual/today-visual-insight-timeline-2026-12-18/iphone/t03-today-visual-recorded-2035-light-timeline-preview.png) · [T24 시계와 기록](../design/phone-design-map/actual/today-visual-insight-timeline-2026-12-18/iphone/t24-today-visual-recorded-2035-light-clock-and-records.png) |
| 오늘 탭 습관 빠른 기록 · `todayHabitQuickRecord` | [#1183](https://github.com/gooson/DUNE/pull/1183) | [T03 고정 습관](../design/phone-design-map/actual/today-life-quick-record-2026-12-18/iphone-today-t03-today-quick-record-pinned.png) · [T21 지난 날짜 저장](../design/phone-design-map/actual/today-life-quick-record-2026-12-18/iphone-past-t21-today-quick-record-past-saved.png) |
| 근육 지도 · `muscleMap` | [#1177](https://github.com/gooson/DUNE/pull/1177) · [#1182](https://github.com/gooson/DUNE/pull/1182) | [A03 앞뒤 지도](../design/phone-design-map/actual/a03-muscle-map-refresh-2026-12-17/regular/map.png) · [원본 세트](../design/phone-design-map/actual/a03-muscle-map-refresh-2026-12-17/regular/quadriceps-original.png) |
| 훈련 준비도 근거 · `trainingReadiness` | [#1175](https://github.com/gooson/DUNE/pull/1175) | [A02 요인 목록](../design/phone-design-map/actual/activity-readiness-factor-evidence-2026-12-16/regular/detail.png) · [수면 근거](../design/phone-design-map/actual/activity-readiness-factor-evidence-2026-12-16/regular/sleep.png) |
| 웰니스 기록 범위와 출처 · `wellnessRecordCoverage` | [#1176](https://github.com/gooson/DUNE/pull/1176) | [H15 기록 범위](../design/phone-design-map/actual/wellness-coverage-provenance-2026-12-16/iPhone-final-h15-coverage.png) · [H16 측정 출처](../design/phone-design-map/actual/wellness-coverage-provenance-2026-12-16/iPhone-final-h16-sources.png) |
| 신체 나이(베타) 근거 · `bodyAgeBeta` | [#1173](https://github.com/gooson/DUNE/pull/1173) · [#1176](https://github.com/gooson/DUNE/pull/1176) | [H15 나이 비교](../design/phone-design-map/actual/wellness-body-age-evidence-2026-12-16/iPhone-h15-ready.png) · [H15 계산 방법](../design/phone-design-map/actual/wellness-body-age-evidence-2026-12-16/iPhone-h15-method-ready.png) |
| Watch 홈 바로 시작과 섭취 · `watchHomeQuickActions` | [#1174](https://github.com/gooson/DUNE/pull/1174) | [H01 운동 시작](../design/phone-design-map/actual/watch-home-intake-2026-12-16/H01-46mm.png) · [H06 커피 기록](../design/phone-design-map/actual/watch-home-intake-2026-12-16/H06-coffee-46mm.png) |
| 탭 구성 · `tabLayout` | [#1180](https://github.com/gooson/DUNE/pull/1180) | [S01 탭 편집](../design/phone-design-map/actual/tab-theme-preferences-2026-12-16/iphone/s01-tab-layout-draft.png) · [T03 저장 결과](../design/phone-design-map/actual/tab-theme-preferences-2026-12-16/iphone/t03-tab-layout-saved-today.png) |
| 테마 미리보기 · `artistThemes` | [#1180](https://github.com/gooson/DUNE/pull/1180) | [S01 밝은 모드](../design/phone-design-map/actual/tab-theme-preferences-2026-12-16/iphone/s01-contour-preview-light.png) · [S01 어두운 모드](../design/phone-design-map/actual/tab-theme-preferences-2026-12-16/iphone/s01-contour-preview-dark.png) |
| 요약 카드 이미지 공유 · `summaryCardSharing` | [#1172](https://github.com/gooson/DUNE/pull/1172) | [컨디션 공유 미리보기](../design/phone-design-map/actual/hero-share-2026-12-15/iphone/condition-preview.png) · [시스템 공유 시트](../design/phone-design-map/actual/hero-share-2026-12-15/iphone/system-sheet.png) |
| 야간 HRV 변화 알림 · `nightlyHRVAlerts` | [#1179](https://github.com/gooson/DUNE/pull/1179) | [T11 HRV 알림](../design/phone-design-map/actual/nightly-hrv-2026-12-16/phone-T11.png) |

## 사용 조건

- 오늘 인사이트는 선택 날짜의 기록과 시간대에 따라 달라진다. 하루 타임라인의 시계에는 시각이 확인된 기록을 표시하며, 시각이 없는 합계와 계획은 별도 영역에서 확인한다.
- 빠른 기록은 라이프에서 고정한 수동 습관에 적용한다. 날짜를 먼저 선택하면 해당 날짜의 기록을 입력하거나 고칠 수 있다.
- 근육 회복과 신체 나이는 추정치다. 원본 세트가 있는 운동은 세트 상세까지 열 수 있고, 웰니스 기록 범위에는 확인된 측정일과 출처를 표시한다.
- 야간 HRV 알림은 건강 알림 설정과 충분한 수면·HRV 기록이 필요하다. 공지 사진은 합성 알림의 표시 상태를 보여준다. 실제 기기의 백그라운드 알림 도착은 별도 검증 범위다.
- Watch 화면은 시뮬레이터에서 직접 시작·섭취 경로를 확인한 자료다. 요약 카드 공유는 지원하는 카드의 값이 있을 때 열린다.

## 1.2.0 검증

1.1.0 공지와 1.1.1 버전 연결을 보존했다. 이번 공지는 한국어·영어·일본어의 제목, 시작 경로, 캡션과 대체 텍스트를 카탈로그에 등록했다.

- iPhone 앱, iPhone 위젯, Watch 앱과 Watch 위젯 번들의 버전은 `1.2.0 (1)`이다. 카탈로그, 번들 사진·영상, 버전 연결과 읽음 상태의 단위 테스트 14개가 통과했다.
- iPhone 17과 iPad Pro 13형(M5)에서 알림함의 단일 공지, 목록과 상세, 전체 화면 사진 열기·닫기, 최대 글씨의 버전·제목·요약을 확인했다. 선택 UI 테스트 4개가 통과했다. [1.2.0 실제 화면](../design/phone-design-map/actual/whats-new-1.2.0/index.html) · [캡처 출처](../design/phone-design-map/actual/whats-new-1.2.0/capture-index.json)
- Duo 접힘과 펼침에서도 같은 알림함·목록·상세·사진 흐름이 통과했다. 실행 전후 외부 LCD와 내부 LCD-1의 활성 상태를 확인했다. 네 화면 형태에서 T11·S05·S06 캡처와 iPhone·iPad 최대 글씨 캡처를 합해 16장을 등록했다. [기기별 실제 화면](../design/phone-design-map/actual/whats-new-1.2.0/index.html)

### 버전별 이력 화면

1.2.0의 현재 공지는 12개이며, 이전 버전 화면에는 1.1.0의 32개와 1.0.0의 21개 공지를 표시한다. 1.0.1 공지는 1.1.0에 포함하고 1.1.1의 기존 버전 연결도 유지한다. 지난 공지 상세의 버전 표시는 선택한 이력과 일치한다.

[iPhone·iPad·Duo 실제 화면 34장](../design/phone-design-map/actual/whats-new-release-history-2026-12-18/index.html) · [검증 출처](../design/phone-design-map/actual/whats-new-release-history-2026-12-18/capture-index.json)
