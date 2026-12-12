# 1.0.1 새 소식

기준은 2026-12-13 원격 main `de5ce2217d080eb312304d21ff22ea16c1854da5`다. [1.0.1 카탈로그](../../DUNE/Data/Resources/whats-new/1.0.1.json)에 제목, 설명, 기기, 경로, 사진 순서와 대체 텍스트를 등록했다. 수분 섭취가 대표 카드다. [1.0.0](whats-new-media-1.0.0.md)의 기능은 같은 ID를 유지하고 최근 변경 표시를 뺐다.

## 노출과 회귀 검사

버전 변경 커밋 `b3ef81ac9`는 생성된 프로젝트만 수정했다. 이후 main의 프로젝트와 생성 기준이 모두 1.0.0이었고, 1.0.1 빌드에서는 일치하는 공지가 없었다. 다음 버전부터는 DUNE/project.yml의 marketingVersion, 생성된 앱과 확장, catalog.json의 첫 항목, 버전 파일과 번들 리소스를 함께 확인한다.

오늘 → 알림 → 새 소식에서 현재 버전 하나를 연다. 같은 빌드 번호로 1.0.0을 읽었어도 1.0.1은 읽지 않은 상태로 시작한다. 공지를 열었다 돌아오면 읽음으로 바뀐다. 실행 시 자동 팝업은 꺼져 있다. WhatsNewManagerTests와 WhatsNewStoreTests가 번들 버전, 이미지와 읽음 처리를 검사한다.

## 사진 출처

아래 폴더는 [실제 화면 맵](../design/phone-design-map/actual/index.html) 아래의 테스트 기록이다. 폴더 안의 파일 순서는 카탈로그 media 순서와 같다. iPhone은 전체 화면을 긴 변 1400px로 축소했다. Watch는 하단 백업 경고를 제외하고 위에서 1px부터 416×375px를 사용했다. 모두 JPEG 품질 78로 저장했다.

| 기능과 머지 | 화면과 기기 | 원본 폴더와 파일 |
|---|---|---|
| life-quick-water · #1147 #1152 | 라이프 750mL, Watch 빠른 기록과 iPhone 전송 대기 · 영어 | [water-visual-2026-12-13](../design/phone-design-map/actual/water-visual-2026-12-13/index.html) · iphone-water-750.png, watch-quick-entry.png, watch-250-confirmation.png |
| nightlySleepPlan · #1148 | H17 구간 선택, H18 알림 꺼짐 · iPhone 영어 | [nightly-sleep-flow-2026-12-13](../design/phone-design-map/actual/nightly-sleep-flow-2026-12-13/index.html) · iphone-h17-night-sleep-full.png, iphone-h18-nightly-plan-normal.png |
| bodyAgeBeta · #1151 #1153 #1158 #1159 | H15 지난 14일 추정치와 계산 기록 · iPhone 영어 | [wellness-body-age-sources-2026-12-13](../design/phone-design-map/actual/wellness-body-age-sources-2026-12-13/index.html) · iPhone-h15-ready.png, iPhone-h15-evidence-ready.png |
| stressContext · #1149 | T05 시간 선택과 T27 기록 근거 · iPhone 영어 | [cumulative-stress-time-context-2026-12-13](../design/phone-design-map/actual/cumulative-stress-time-context-2026-12-13/index.html) · iphone/overlap.png, iphone/evidence.png |
| workoutShareCard · #1146 | W28 달리기, W28P 위치와 심박수 제외 · iPhone 한국어 | [workout-share-editions-2026-12-12](../design/phone-design-map/actual/workout-share-editions-2026-12-12/index.html) · phone-W28.png, phone-W28P.png |
| caffeineHistory · #1147 | 이전 시각 선택과 75mg 저장 내역 · iPhone 영어 | [life-intake-2026-12-13](../design/phone-design-map/actual/life-intake-2026-12-13/index.html) · iphone-caffeine-earlier.png, iphone-caffeine-history.png |
| equipmentFloors · #1154 | W23 주변 기구, C10 연결 끊김 · iPhone과 Watch 영어 | [gym-equipment-live-2026-12-13](../design/phone-design-map/actual/gym-equipment-live-2026-12-13/index.html) · iphone-w23-discovered.png, watch-c10-last-floors.png |

기구 화면은 테스트 기구와 합성 수신값을 사용했다. 호환 실물 기기와의 전송은 별도 확인 대상이다.

Watch의 저장 화면은 iPhone 수신 대기까지 보여 준다. 실제 페어링 환경의 전달 여부는 별도 확인 대상이다. #1145 러닝 음성 안내는 [실기기 헤드폰 재생 검증](../solutions/architecture/2026-12-12-watch-running-iphone-headphones.md)과 공지용 자료 확보 전까지 보류했다. #1150 개발용 스냅샷 정리는 제외했다.

## 기존 공지의 사진 전환

기존 사진 12장을 검토했다. 1.0.1은 이 중 11장을 유지하고 운동 경로 공유의 두 번째 사진만 [W28S 경로 포스터 설정](../design/phone-design-map/actual/workout-share-editions-2026-12-12/phone-W28S-poster-location.png)으로 교체했다. RoutePrivacy는 iPhone 한국어 화면으로 위치 공개를 켜고 심박수를 제외한 상태다. 1.0.0은 당시의 공유 화면을 유지한다.

두 버전에서 다음 24장을 공유한다. 15개 항목의 ID를 유지하고 제목과 요약, 시작 경로, 지원 기기, 단계별 캡션과 대체 텍스트를 각 버전 JSON과 공용 문자열에 연결했다. 아래는 기준 커밋의 iPhone 시뮬레이터 화면이다. InclineWatch는 Apple Watch, TodayWidget은 위젯, LiveRun은 시스템 실시간 현황이다. 위젯과 백업은 한국어, 나머지는 영어 또는 한영 혼용이다. 원본 전체를 최대 1400px JPEG로 내보냈으며 복구 키는 가려져 있다. Siri 항목은 앱의 조회 결과를 보여 준다.

| 항목 | 앱 이미지 | 원본과 화면 ID |
|---|---|---|
| siriHealthQueries | SiriSleep | [SQ08-sleep.png](../design/full-redesign-map/review/siri-health-queries-2026-10-30/iphone-sdk272/images/SQ08-sleep.png) |
| siriHealthQueries | SiriWorkouts | [SQ02-workoutSummary.png](../design/full-redesign-map/review/siri-health-queries-2026-10-30/iphone-sdk272/images/SQ02-workoutSummary.png) |
| notifications | NotificationDetail | [T12.png](../design/phone-design-map/actual/regular/images/T12.png) |
| widgets | TodayWidget | [iphone-today-large.png](../design/phone-design-map/actual/home-screen-widgets-2026-12-01/iphone-today-large.png) |
| exerciseLogging | QuickExercise | [W02.png](../design/phone-design-map/actual/regular/images/W02.png) |
| exerciseLogging | StrengthSet | [W06.png](../design/phone-design-map/actual/regular/images/W06.png) |
| trainingReadiness | ReadinessFactors | [light-A02.png](../design/phone-design-map/actual/red-breath-2026-12-12/iphone/light-A02.png) |
| muscleMap | RecoveryMap | [A03.png](../design/phone-design-map/actual/regular/images/A03.png) |
| personalRecordsRevamp | RunningBest | [iphone-personal-records.png](../design/phone-design-map/actual/badge-reveal-2026-12-12/images/iphone-personal-records.png) |
| treadmillIncline | InclineControl | [iphone-W24.png](../design/phone-design-map/actual/treadmill-incline-2026-11-30/images/iphone-W24.png) |
| treadmillIncline | InclineWatch | [watch-editor.png](../design/phone-design-map/actual/treadmill-incline-2026-11-30/images/watch-editor.png) |
| advancedSleepAnalysis | SleepWeek | [sleep.png](../design/phone-design-map/actual/recent-screen-redesign-2026-12-07/iphone/sleep.png) |
| advancedSleepAnalysis | SleepMissing | [sleep-gap.png](../design/phone-design-map/actual/recent-screen-redesign-2026-12-07/iphone/sleep-gap.png) |
| sleepDebt | DebtGauge | [close-return.png](../design/full-redesign-map/review/h12-sleep-debt-explanation-native-2026-11-06/assets/iphone-normal/close-return.png) |
| sleepDebt | DebtGuide | [H12.png](../design/phone-design-map/actual/regular/images/H12.png) |
| postureAssessment | PostureResults | [P04.png](../design/phone-design-map/actual/regular/images/P04.png) |
| postureAssessment | PostureHistory | [P05.png](../design/phone-design-map/actual/regular/images/P05.png) |
| habits | HabitCreate | [L02.png](../design/phone-design-map/actual/regular/images/L02.png) |
| habits | HabitWeekly | [L08.png](../design/phone-design-map/actual/regular/images/L08.png) |
| watchWorkoutLiveActivity | LiveRun | [iphone_notification_running.png](../design/phone-design-map/actual/live-activity/images/iphone_notification_running.png) |
| encryptedRecordBackup | BackupOptions | [S01-encrypted-backup-file.png](../design/phone-design-map/actual/workout-restore-2026-11-28/S01-encrypted-backup-file.png) |
| encryptedRecordBackup | BackupKey | [S01-backup-key-hidden.png](../design/phone-design-map/actual/workout-restore-2026-11-28/S01-backup-key-hidden.png) |
| artistThemes | OceanPreview | [S01-oceanCool-dark.png](../design/phone-design-map/actual/theme-preview-2026-11-22/iphone/S01-oceanCool-dark.png) |
| artistThemes | OceanToday | [T03-ocean-dark.png](../design/phone-design-map/actual/theme-preview-2026-11-22/iphone/T03-ocean-dark.png) |

## 화면 검수

[실제 화면 25장](../design/phone-design-map/actual/whats-new-1.0.1/index.html)에는 대표 카드, 기존 공지, 상세, 큰 글씨 화면을 구분해 담았다. 1.0.1에는 대표 1개, 최근 변경 6개, 기존 21개가 있다. 사진은 총 51장이다.

- 805d7c87c 기준에서 iPhone과 iPad의 오늘 → 알림 → 새 소식 진입과 수분 섭취 상세, 설정에서 들어간 기존 알림 카드와 사진 상세가 통과했다. Duo는 접힘 목록 → 펼침 목록 → 상세 → 접힘 상세 → 뒤로 가기를 확인했다. 활성 화면 ID는 1 → 3 → 1이었다.
- 운동 기구 추가 전 d5e58754d 기준에서 iPhone 최대 글씨와 읽음 처리, 근육 지도, 위젯, 수면 부채 사진 상세도 통과했다. 모든 카드의 화면을 개별적으로 열어 본 것은 아니다.

- de5ce2217 기준으로 신체 나이 공지를 14일 기준으로 교체했다. iPhone, iPad, Duo의 카드와 상세 8장을 추가했다. 세 기기에서 설명과 두 사진의 확대 및 닫기를 검사했고 단위 검사 14건도 통과했다.
- 첫 Duo 검사에서 펼침 직후 다른 카드가 열렸다. 방향을 다시 확인하고 재배치된 신체 나이 카드의 보이는 본문을 누른 검사에서 상세 진입, 접힘 복귀와 사진 검증이 통과했다. 앱의 입력 처리 코드는 바꾸지 않았다.
- 이후 통합한 #1155의 에너지 추정 예시는 Debug 전용이므로 공지에서 제외했다.
