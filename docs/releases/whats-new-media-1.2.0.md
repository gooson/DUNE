---
tags: [release, whats-new, capture, localization]
date: 2026-12-18
category: release
status: draft
---

# DUNE 1.2.0 새 소식

앱에서는 **오늘 → 알림 → 새 소식**에서 열어요. 오늘 인사이트를 대표로 표시하고, 이번 버전에서 바뀐 기능 17개를 소개해요. 이전 버전을 열면 1.1.0(1.0.1 공지 포함)과 1.0.0의 지난 공지를 펼쳐 볼 수 있어요.

## App Store 새 소식

### 한국어

- 오늘 인사이트에서 시간대에 맞는 수면·활동 요약을 보고, 24시간 타임라인에서 하루 기록을 살펴봐요. 고정한 습관도 오늘 탭에서 바로 기록할 수 있어요. 지난 날짜의 기록도 추가하거나 수정할 수 있어요.
- 근육 회복 추정치, 운동 세트, 훈련 준비도 점수의 근거를 확인해요. 새로운 오늘 운동량 카드에서는 누적 운동량과 권장 범위를 비교하고 운동별 기여를 한 화면에서 살펴봐요.
- 웰니스에서 날짜별 측정값과 출처, 신체 나이(베타)의 추정 근거를 확인해요. 수면·HRV·안정시 심박수·걸음·체중의 최근 5일과 이전 평균을 비교하고 추세 변화 알림을 설정할 수 있어요. 야간 HRV가 평소보다 낮은 상태가 이어지면 알림을 받을 수도 있어요.
- Apple Watch 홈에서 운동을 바로 시작하고 물이나 커피를 기록해요. 목표와 운동 기록을 달성하면 성취 알림을 받고, 러닝 중에는 더 간결한 구간 음성 안내를 들을 수 있어요.
- 탭 순서와 테마를 꾸미고 세 가지 새로운 앱 아이콘을 선택해요. 홈 화면 검색에서 '듄'으로 DUNE을 찾을 수 있어요.
- 오늘 인사이트, 하루 타임라인, 건강·운동 기록과 습관 요약을 피드 또는 스토리 이미지로 공유해요. 테마·밝기·날짜와 타임라인 시각을 선택할 수 있어요.

### English

- See sleep and activity summaries throughout the day in Today Insight, explore your records on a 24-hour timeline, and log pinned habits directly in Today. You can also add or edit records for earlier dates.
- Check estimated muscle recovery, recorded sets, and the measurements behind your readiness score. The redesigned Today’s Workout Load card combines your accumulated load, suggested range, and each workout’s contribution.
- Explore dated Wellness readings and sources, plus the evidence behind Body Age (Beta). Compare the last five completed days with earlier averages for sleep, HRV, resting heart rate, steps, and weight, and enable alerts for sustained changes. You can also receive an alert when overnight HRV stays below your usual range.
- Start workouts or log water and coffee from Apple Watch Home. Celebrate goals and workout achievements in rich Watch notifications, and hear clearer running split announcements.
- Arrange tabs, preview themes, choose from three new app icon styles, and find DUNE more easily using localized app names.
- Share insights, timelines, health and workout records, and habit summaries as feed or story images, choosing the theme, appearance, and which dates or timeline times to show.

### 日本語

- 「今日のインサイト」で時間帯に合った睡眠や活動の概要を確認し、24時間のタイムラインで記録を振り返れます。固定した習慣も「今日」から記録できます。過去の日付の記録も追加・編集できます。
- 筋肉の回復推定値、セット数、トレーニング準備度の根拠を確認できます。新しい運動負荷カードでは累積負荷、推奨範囲、ワークアウト別の寄与をまとめて表示します。
- 「ウェルネス」で測定値の日付や記録元、身体年齢（ベータ）の推定根拠を確認できます。睡眠・HRV・安静時心拍数・歩数・体重の直近5日と以前の平均を比較し、傾向の変化を通知できます。夜間のHRVが普段の範囲を下回る状態が続くと、通知を受け取れます。
- Apple Watchのホームからワークアウトの開始や水分・コーヒーの記録ができます。達成を通知と演出で振り返り、ランニングの区間音声案内もさらに簡潔になりました。
- タブを並べ替え、テーマをプレビューし、3種類の新しいアプリアイコンを選べます。日本語のアプリ名「DUNE デューン」に対応しました。
- インサイト、タイムライン、健康・ワークアウトの記録、習慣の概要をフィードやストーリー向けの画像として共有できます。テーマ・外観・日付や時刻の表示を選べます。

스페인어와 중국어 간체·번체 초안은 [6개 로케일 스토어 메타데이터](store-1.2.0/metadata.json)에 함께 갱신했다.

## 앱 공지에 사용한 화면

1.1.1 출시 커밋 `432b34704` 이후 `d4506d5a5`까지의 최초 출시 범위와, 이후 `fb39647ea`까지의 추가 병합 이력을 확인했다. 공지 사진은 해당 기능을 통합할 때 합성 기록으로 촬영한 실제 시뮬레이터 PNG에서 가져왔다. 최초 공지 사진은 전체 프레임을 유지해 긴 변 최대 1400px, JPEG 품질 82로 변환했다. PR #1188 이후 사진은 앱 번들의 HEIC 경로를 사용한다. 이번 추가·변경 13개 사진은 원본 픽셀 크기와 전체 프레임을 유지하고 HEIC 품질 90으로 변환했다. 각 원본 디렉터리의 갤러리에 기기·상태·검증 출처가 있다. [변경 범위](https://github.com/gooson/DUNE/compare/432b34704...d4506d5a5) · [1.2.0 카탈로그](../../DUNE/Data/Resources/whats-new/1.2.0.json)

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
| 하루 기록 이미지 공유 · `summaryCardSharing` | [#1172](https://github.com/gooson/DUNE/pull/1172) · [#1196](https://github.com/gooson/DUNE/pull/1196) | [오늘 인사이트 공유 버튼](../design/phone-design-map/actual/unified-share-2026-12-18/iphone/today-insight-root.png) · [하루 타임라인 미리보기](../design/phone-design-map/actual/unified-share-2026-12-18/iphone/timeline-preview.png) · [시스템 공유창](../design/phone-design-map/actual/unified-share-2026-12-18/iphone/system-sheet.png) |
| 야간 HRV 변화 알림 · `nightlyHRVAlerts` | [#1179](https://github.com/gooson/DUNE/pull/1179) | [T11 HRV 알림](../design/phone-design-map/actual/nightly-hrv-2026-12-16/phone-T11.png) |
| 오늘 운동량 카드와 통합 상세 · `dailyWorkoutLoad` | [#1189](https://github.com/gooson/DUNE/pull/1189) · [#1191](https://github.com/gooson/DUNE/pull/1191) | [운동량 카드](../design/phone-design-map/actual/workout-load-visual-detail-2026-12-18/iphone/summary.png) · [통합 상세](../design/phone-design-map/actual/workout-load-visual-detail-2026-12-18/iphone/contributions.png) |
| 건강 지표의 추세 변화 · `healthTrendChanges` | [#1186](https://github.com/gooson/DUNE/pull/1186) | [최근 5일 비교](../design/phone-design-map/actual/health-trend-alerts-2026-12-18/iphone/hrv-decrease.png) · [지표별 알림 설정](../design/phone-design-map/actual/health-trend-alerts-2026-12-18/iphone/settings-metric-changed.png) |
| 손목 위의 성취 · `watchCelebrationNotifications` | [#1190](https://github.com/gooson/DUNE/pull/1190) | [Watch 시스템 성취 알림](../design/phone-design-map/actual/watch-celebration-2026-12-18/Watch%2046mm/system-alert.png) · [목표와 실제 수치](../design/phone-design-map/actual/watch-celebration-2026-12-18/Watch%2046mm/system-metrics.png) · [성취 효과 다시 보기](../design/phone-design-map/actual/watch-celebration-2026-12-18/Watch%2046mm/system-to-reveal.png) |
| 러닝 구간 음성 안내 · `watchRunningAudio` | [#1192](https://github.com/gooson/DUNE/pull/1192) | [C17 음성 설정](../design/phone-design-map/actual/watch/images/C17.png) |
| 새 앱 아이콘 · `appIconStyles` | [#1195](https://github.com/gooson/DUNE/pull/1195) | [3가지 아이콘](../design/phone-design-map/actual/icon-composer-2026-12-18/iphone/S08-choices.png) · [테마 시작 화면](../design/phone-design-map/actual/icon-composer-2026-12-18/iphone/S08-forest.png) |

## 사용 조건

- 오늘 인사이트는 선택 날짜의 기록과 시간대에 따라 달라진다. 하루 타임라인의 시계에는 시각이 확인된 기록을 표시하며, 시각이 없는 합계와 계획은 별도 영역에서 확인한다.
- 빠른 기록은 라이프에서 고정한 수동 습관에 적용한다. 날짜를 먼저 선택하면 해당 날짜의 기록을 입력하거나 고칠 수 있다.
- 근육 회복과 신체 나이는 추정치다. 원본 세트가 있는 운동은 세트 상세까지 열 수 있고, 웰니스 기록 범위에는 확인된 측정일과 출처를 표시한다.
- 야간 HRV 알림은 건강 알림 설정과 충분한 수면·HRV 기록이 필요하다. 공지 사진은 합성 알림의 표시 상태를 보여준다. 실제 기기의 백그라운드 알림 도착은 별도 검증 범위다.
- Watch 화면은 시뮬레이터에서 직접 시작·섭취 경로를 확인한 자료다. 요약 카드 공유는 지원하는 카드의 값이 있을 때 열린다.

## 1.2.0 최초 공지 검증

1.1.0 공지와 1.1.1 버전 연결을 보존했다. 이번 공지는 한국어·영어·일본어의 제목, 시작 경로, 캡션과 대체 텍스트를 카탈로그에 등록했다.

- iPhone 앱, iPhone 위젯, Watch 앱과 Watch 위젯 번들의 버전은 `1.2.0 (1)`이다. 카탈로그, 번들 사진·영상, 버전 연결과 읽음 상태의 단위 테스트 14개가 통과했다.
- iPhone 17과 iPad Pro 13형(M5)에서 알림함의 단일 공지, 목록과 상세, 전체 화면 사진 열기·닫기, 최대 글씨의 버전·제목·요약을 확인했다. 선택 UI 테스트 4개가 통과했다. [1.2.0 실제 화면](../design/phone-design-map/actual/whats-new-1.2.0/index.html) · [캡처 출처](../design/phone-design-map/actual/whats-new-1.2.0/capture-index.json)
- Duo 접힘과 펼침에서도 같은 알림함·목록·상세·사진 흐름이 통과했다. 실행 전후 외부 LCD와 내부 LCD-1의 활성 상태를 확인했다. 네 화면 형태에서 T11·S05·S06 캡처와 iPhone·iPad 최대 글씨 캡처를 합해 16장을 등록했다. [기기별 실제 화면](../design/phone-design-map/actual/whats-new-1.2.0/index.html)

### 버전별 이력 화면

PR #1187 당시 1.2.0의 현재 공지는 12개였으며, 이전 버전 화면에는 1.1.0의 32개와 1.0.0의 21개 공지를 표시한다. 1.0.1 공지는 1.1.0에 포함하고 1.1.1의 기존 버전 연결도 유지한다. 지난 공지 상세의 버전 표시는 선택한 이력과 일치한다.

[iPhone·iPad·Duo 실제 화면 34장](../design/phone-design-map/actual/whats-new-release-history-2026-12-18/index.html) · [검증 출처](../design/phone-design-map/actual/whats-new-release-history-2026-12-18/capture-index.json)

## 최신 개발본 반영 (2026-12-19)

원격 `main` `fb39647ea`까지 최초 부모 이력과 병합된 전체 이력을 대조했다. 1.2.0은 현재 17개 공지, 누적 54개 고유 기능 ID를 포함한다. 기존 1.1.0(32개)·1.0.0(21개) 공지는 유지한다.

- #1186 건강 추세 변화, #1189·#1191 운동량 카드 및 상세, #1190 Watch 성취, #1192 러닝 음성, #1195 세 가지 아이콘, #1196 통합 이미지 공유를 공지에 반영했다. 운동량·러닝·공유는 기존 기능 ID를 사용했다.
- #1194는 로컬 앱 이름과 검색 동의어 개선을 스토어 새 소식에 기록했다. 한국어 Spotlight 검색은 해당 PR에서 실제 확인했으며 Siri 음성 호출은 별도 검증이 필요하다. #1188의 앱 번들 이미지 압축과 #1193의 개발 도구 변경은 앱 공지 개수에 포함하지 않았다.
- 건강 추세는 완료된 최근 5일과 이전 기록을 비교하며 충분한 기록이 조건이다. 알림은 설정과 시스템 권한에 따라 달라진다. 운동량은 기록에서 확인 가능한 강도와 시간에 의존한다.
- Watch 성취 캡처는 합성 기록이며 알림 미러링은 페어링 및 시스템 권한에 따라 달라진다. 러닝 안내의 설정 화면은 기존 실제 C17 캡처이며 발화 변경은 #1192의 생성 문구·음성 선택 검증으로 확인했다. 실기기 발음과 이어폰 출력은 별도 검증 범위다.
- 앱 아이콘은 지원하는 시스템에서 변경할 수 있고 시작 화면 색은 선택 테마를 따른다. 공유는 기록이 존재하는 지원 카드에서 열리며 선택한 공개 항목을 이미지 미리보기에서 확인한다.

[최신 원격 변경 범위](https://github.com/gooson/DUNE/compare/4d4dd14a5...fb39647ea) · [건강 추세 실제 화면](../design/phone-design-map/actual/health-trend-alerts-2026-12-18/index.html) · [통합 공유 실제 화면](../design/phone-design-map/actual/unified-share-2026-12-18/index.html)

### 최신 공지 검증

- `WhatsNewManagerTests` 12개가 통과했다. 현재·이전 공지의 전체 54개 ID, 17개 현재 공지의 순서, 1.0.1 이력 통합, 번들 사진과 영상 로드 및 이전 버전 조회를 확인했다.
- iPhone 17 iOS 27.3에서 `testLatestReleaseAnnouncements`와 `testReleaseHistorySeparatesVersions`가 통과했다. 17개 수, 건강 추세·Watch 성취·통합 공유의 실제 사진과 상세 버전, 이전 1.1.0·1.0.0 공지의 펼침 및 복귀를 확인했다.
- 카탈로그 번역 및 수동 관리 포맷, 기존 세 버전 JSON의 바이트 일치, 13개 HEIC의 원본 해상도, 실제 디코딩 가독성, 레이아웃 시안의 85개 PNG 링크를 확인했다.
- [최신 iPhone 실제 화면 9장](../design/phone-design-map/actual/whats-new-1.2.0-latest-2026-12-19/index.html) · [캡처 출처](../design/phone-design-map/actual/whats-new-1.2.0-latest-2026-12-19/capture-index.json). 이번에는 공지와 미디어만 변경해 기존 기기별 레이아웃을 재사용했다. iPad·Duo의 새 공지 화면은 이번 실행에서 재촬영하지 않았다.
