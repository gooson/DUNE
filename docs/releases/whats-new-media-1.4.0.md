---
tags: [release, whats-new, capture, localization]
date: 2026-12-23
category: release
status: draft
---

# DUNE 1.4.0 새 소식

Today → 알림 → 새 소식에서 식사·영양을 대표 기능으로 안내하고 총 열한 개의 공지를 제공한다. 이전 버전 목록에서 1.3.0 및 앞선 버전의 공지도 열 수 있다. [App Store 새 소식 6개 언어](store-1.4.0/whats-new.json) · [스토어 문구와 사용 조건](store-1.4.0/README.md)

## 기능별 공지와 자료

1.3.0 출시 설정 직후 `51be14bc8`(#1228)부터 `7d260e984`(#1254)까지 [변경 범위](https://github.com/gooson/DUNE/compare/51be14bc8...7d260e984)를 검토했다. 기능 통합 단계에서 실제 앱의 합성 기록으로 촬영된 화면을 공지 원본으로 사용한다. [사진별 원본·SHA-256·크기](store-1.4.0/media-provenance.json)는 각 앱 번들 이미지와 원본을 연결한다. 원본 갤러리에는 개별 캡처의 기기, 빌드 및 검증 범위가 있다.

| 공지 ID | 변경 PR | 사용 경로·결과·조건 | 공개용 실제 화면 원본 (미디어 구성) |
| --- | --- | --- | --- |
| `mealNutrition` (대표) | #1237 | iPhone·iPad의 Life → 빠른 기록 → 식사 추가에서 검색, 최근·즐겨찾기, 수동 입력, 사진, 영양표 및 등록 바코드를 활용한다. 음식·분량·기준량을 검토하고 저장하며 Wellness → 영양에서 기록된 영양 합계와 누락을 확인한다. 혈당은 건강 앱의 날짜·출처별 측정값을 권한과 자료가 있을 때 표시한다. 식사와 혈당의 관계는 관찰 정보이며 불충분한 영양 점수는 산출 준비 상태로 안내한다. 사진의 음식 후보·분량을 사용자가 확인해야 하고 인식 지원은 기기별로 달라진다. | [식사 추가·검색·영양 상세](../design/phone-design-map/actual/meal-nutrition-2026-12-23/index.html) (3장) |
| `dailyCheckIn` | #1240, #1241 | iPhone·iPad의 Today → 체크인에서 알림의 반복 방식과 시각을 정하고 운동·생활 습관을 돌아본다. 회고는 선택 사항으로 저장·편집 또는 건너뛰기 할 수 있다. 알림에는 OS 권한이 필요하며 체크인 후 이미 예약된 당일 알림이 도착할 수 있다. 최신 내비게이션에서 상단 저장과 시스템 뒤로가기를 사용한다. | [일정과 회고](../design/phone-design-map/actual/briefing-checkin-2026-12-23/index.html) (2장). 최신 #1241의 화면을 우선 사용한다. |
| `briefingArchive` | #1240 | iPhone·iPad의 Today → 지난 브리핑 또는 아침 브리핑 상단에서 선택 날짜에 최초 열람한 브리핑과 현재 같은 날짜의 측정을 확인한다. 원문의 표시값은 보관하며 현재 읽은 값과 출처는 구분한다. 이전 원문이 없거나 기록 조회가 불가능할 때 해당 상태를 보여준다. 보관은 기기별 로컬 저장이다. | [지난 브리핑 목록·상세](../design/phone-design-map/actual/briefing-checkin-2026-12-23/index.html) (2장) |
| `intakeTrends` | #1244 | iPhone·iPad의 Life → 빠른 기록 → 수분과 카페인 카드에서 추이를 열고 7·30·90일을 선택한다. 날짜별 실제 기록과 당시 목표·한도를 확인하고 원하는 날짜를 선택할 수 있다. 빠진 날짜는 미기록 상태로 구분한다. | [수분·카페인 추이](../design/phone-design-map/actual/life-intake-trends-2026-12-23/index.html) (2장) |
| `repeatDrinkIntake` | #1244 | iPhone·iPad의 Life → 빠른 기록 → 수분과 카페인 및 Apple Watch의 섭취 기록에서 최근 확인된 해당 종류의 물·카페인 기록을 다시 기록한다. 카페인 음료의 수분량과 포함 선택을 함께 유지하며 과거 날짜에서는 시간을 확인한다. 최근 이력이 있어야 실행할 수 있다. Watch의 최근 기록 수신 및 실제 기기 간 전달은 별도 검증 대상이다. | [최근 섭취량 다시 기록 및 Watch](../design/phone-design-map/actual/life-intake-trends-2026-12-23/index.html) (3장) |
| `habitQuickPins` | #1244, #1248 | iPhone·iPad의 Life → 빠른 기록 → 고정 편집에서 원하는 수동 습관을 선택한다. 날짜 아래 고정된 일반 기록 행에서 체크·수치·시간을 기록하고 다시 조회한다. 기존 기록과 고정 선택을 보존한다. 자동 연결, 보관 및 간격 일정의 습관은 고정 선택 대상에서 제외된다. | [고정 편집·날짜 아래 기록 행](../design/phone-design-map/actual/life-habit-pins-2026-12-23/index.html) (2장). #1248의 최신 UI를 사용한다. |
| `badgeCollectionPosters` | #1242, #1245, #1247 | iPhone·iPad의 Today·Activity·Wellness·Life 배지 컬렉션 전체 → 상단 공유. 별의 왕관 또는 명예의 전당을 선택하고 피드·스토리 비율, 테마, 밝기, 날짜·앱 QR을 설정한다. 확대 및 단일 JPEG 공유를 지원한다. 획득 배지가 있어야 하며 96종을 넘는 경우 기본 조형 통합과 기타 배지 수로 전체 수량을 나타낸다. | [단일 이미지 공유](../design/phone-design-map/actual/badge-collection-single-image-2026-12-23/index.html) · [최신 테마 적용](../design/phone-design-map/actual/badge-collection-theme-2026-12-23/index.html) (2장). 초기 다중 페이지 화면은 변경 이력에 보존한다. |
| `leagueRankingUpdates` | #1230, #1234, #1243, #1246, #1249 | iPhone·iPad의 Today·Activity → 운동 리그 → 5K 타임·순위. Game Center 연결과 종목별 게시 동의, 검증 가능한 완료 운동과 거리·시간 표본이 필요하다. 인정되는 실내·실외 러닝의 측정 구간을 사용하고 이전 운동에서 읽을 수 있는 거리 자료를 재평가한다. 미확인 간격의 시간은 포함하며 거리값을 더하지 않는다. 세계·친구 순위 조회를 게시 처리와 독립적으로 제공하고 요청 실패 시 기존 결과를 보존한다. 친구 필터는 표시 범위를 선택하며 동의한 종목의 점수는 전 세계 순위표에 공개된다. | [5K 인정 기준](../design/phone-design-map/actual/competition-indoor-five-k-2026-12-23/index.html) · [최신 순위 복구](../design/phone-design-map/actual/competition-ranking-recovery-2026-12-23/index.html) (2장). [연결 상태](../design/phone-design-map/actual/competition-authentication-2026-12-23/index.html)도 기능 근거로 확인한다. |
| `weeklyIronTotal` | #1251 | Today·Activity → 운동 리그 → 누적 중량. 완료한 근력 세트의 중량과 반복 횟수로 주간 누적 중량을 확인하고 반영된 운동을 열 수 있다. Game Center 세계·친구 순위는 연결, 종목별 게시 동의 및 순위표 제공 조건을 충족해야 한다. | [누적 중량과 반영 운동](../design/phone-design-map/actual/competition-iron-total-2026-12-23/index.html) (2장) |
| `allRunningHistory` | #1253 | Activity → 러닝 운동 상세 → 전체 세션 보기에서 Apple 건강 및 DUNE에 저장된 달리기 기록을 확인한다. 연결된 중복 기록은 합치고 오래된 기록의 거리·시간 및 상세 진입을 제공한다. 건강 앱 기록을 읽는 권한과 자료가 필요하다. | [러닝 진입·전체 이력](../design/phone-design-map/actual/running-history-2026-12-23/index.html) (2장) |
| `adaptiveNotificationDetails` | #1254 | Today → 알림 및 설정 → 기타 알림에서 상황별 메시지와 알림 미리보기를 확인한다. 건강 수치·배지와 Watch 알림의 표시를 개선했다. 일일 요약에 실제 수치를 포함하는 설정은 기본으로 꺼져 있으며 사용자가 선택한다. | [알림 미리보기·개인정보 설정·Watch](../design/phone-design-map/actual/adaptive-notification-copy-2026-12-24/index.html) (3장) |

## PR별 공개 대상 검토

아래 범위에는 #1229–#1254의 PR이 포함된다. #1250은 1.4.0 (1) 공지와 배포 준비 기록이다. #1242는 병합된 다른 브랜치의 이력에도 포함되어 있으며 `8f7c6feab`에서 확인했다.

| PR | 변경 | 공개 처리 |
| --- | --- | --- |
| #1229 | 운동 배지 복원 후 그리드 안정화 | 기존 배지 컬렉션 품질 보완. 별도 공지 제외. [실제 화면](../design/phone-design-map/actual/workout-badge-grid-stability-2026-12-22/index.html) |
| #1230 | 운동 리그의 현재 탭 내 내비게이션 | `leagueRankingUpdates`의 진입 경로에 반영. [내비게이션](../design/phone-design-map/actual/competition-engagement-2026-12-22/navigation/index.html) |
| #1231 | 시뮬레이터 인벤토리 검사 | 개발·검증 도구. 제외. |
| #1232 | Xcode 테스트 경고 해소 | 테스트 품질. 제외. |
| #1233 | Watch 컴플리케이션 마크 가독성 | 기존 Watch 런처 마크의 표시 품질 보완. 별도 공지 제외. [실제 화면](../design/phone-design-map/actual/watch-face-complication/index.html) |
| #1234 | Game Center 인증·참여 상태 유지 | `leagueRankingUpdates`의 연결 상태 개선에 포함. |
| #1235 | 운동 리그 종목별 메달 원화 | 기존 리그의 디자인 품질 보완. 별도 공지 제외. [실제 화면](../design/phone-design-map/actual/competition-medals-2026-12-23/index.html) |
| #1236 | 시뮬레이터 인벤토리 정리 | 개발 환경 관리. 제외. |
| #1237 | 식사·영양 | 대표 `mealNutrition`. |
| #1238 | CI·전용 시뮬레이터 실행 정책 | 출시·검증 도구. 제외. |
| #1239 | 머지 후 원격 브랜치 정리 | 저장소 관리. 제외. |
| #1240 | 브리핑 보관·체크인 | `dailyCheckIn`, `briefingArchive`. |
| #1241 | 체크인 내비게이션 보완 | `dailyCheckIn` 최신 동작에 반영. |
| #1242 | 전체 획득 배지 기념 포스터 | `badgeCollectionPosters`. 후속 변경을 포함한 최신 방식으로 안내. |
| #1243 | 실내 러닝 5K 인정 | `leagueRankingUpdates`. |
| #1244 | 섭취 추이와 최근량 | `intakeTrends`, `repeatDrinkIntake`, 습관 고정의 선행 변경. |
| #1245 | 포스터 한 장 공유 | `badgeCollectionPosters` 최신 공유 결과에 반영. |
| #1246 | 이전 러닝 거리 자료 복구 | `leagueRankingUpdates`. |
| #1247 | 배지 포스터 테마 팔레트 적용 | `badgeCollectionPosters`의 최신 색상 반영. |
| #1248 | Life 습관 고정 화면 개선 | `habitQuickPins` 최신 기록 행으로 안내. |
| #1249 | 운동 리그 게시·순위 조회 복구 | `leagueRankingUpdates` 최신 순위 결과에 반영. |
| #1250 | 1.4.0 첫 공지 및 배포 준비 | 1.4.0 (1) 릴리스 기록. |
| #1251 | 주간 누적 중량 리그 | `weeklyIronTotal`. |
| #1252 | CI 실패 안정화 | 개발·검증 도구. 제외. |
| #1253 | 전체 러닝 이력 및 운동 상세 간격 | `allRunningHistory`. 상세 간격은 기존 품질 보완. |
| #1254 | 상황에 맞는 알림과 미리보기 | `adaptiveNotificationDetails`. |

## 기존 기능 검증 및 공개 조건

- 식사·영양은 합성 데이터로 지원 음식 검색·인식과 UI 저장·재조회, 카탈로그 및 건강 앱 데이터 모델을 검증했다. 실제 사용자 건강 데이터 접근·카메라·혈당 수신은 별도 범위다. [식사 기록 구현 및 기기 검증](../solutions/architecture/2026-12-23-meal-nutrition-catalog-and-source-integrity.md)
- 체크인 및 브리핑 원문 보존은 초기 격리 물리 iPad와 iPhone 시뮬레이터에서 확인했다. 체크인 후속 UI는 전용 iPhone·iPad 시뮬레이터에서 재검증했다. 실제 알림 배너 도착과 알림을 통한 진입은 미검증이다. [보관 및 체크인 구현](../solutions/architecture/2026-12-23-briefing-archive-checkin.md)
- 섭취 추이·최근량 반복 및 습관 고정은 기기별 실제 UI와 합성 기록 재조회를 확인했다. 페어링된 iPhone·Watch 시뮬레이터에서 실제 최근량 수신은 확인되지 않았으며 개별 기기에서의 동작과 실제 페어링 전송을 구분한다. [섭취 및 고정 검증](../solutions/architecture/2026-12-23-life-intake-trends-recent-amount.md)
- 포스터는 합성 배지의 실제 확대·테마 선택·시스템 공유 창을 검증했다. 최종 단일 JPEG 경로를 안내하며 외부 앱으로 발송하는 동작은 미검증이다. [포스터 공유 검증](../solutions/architecture/2026-12-23-grand-badge-collection-sharing.md)
- Game Center의 실제 계정에서 프리시즌 순위표 일정 불일치의 원인을 진단했고 대응 로직을 적용했다. 점수 게시 자체는 계정과 동의, 인정 가능한 기기 기록이 필요하다. 정규 리그는 한국 시간 12월 28일 00:00에 시작해 매주 반복되도록 설정되어 있다. 최초 실제 정규 회차와 이전 사용자 운동의 복구 및 실제 계정 게시 결과는 별도 확인 대상이다. [5K 인정 범위](../solutions/general/2026-12-23-competition-indoor-five-k.md) · [거리 원본 복구](../solutions/general/2026-12-23-competition-five-k-backfill.md) · [순위 복구 및 일정 근거](../solutions/general/2026-12-23-competition-ranking-recovery.md)

## 최신 main 갱신

1.4.0 (2)는 `7d260e984`까지 공지 3개와 실제 기능 화면 7장을 추가해 누적 공지 ID 72개, 이번 버전 11개, 사진 25장으로 구성한다. 누적 중량의 실제 계정 순위 및 게시, 건강 앱의 개인 기록과 실제 알림 전달은 별도 확인 범위다.

- App Store Connect의 최신 새 소식 6개 언어를 저장했으며 모두 원문과 일치하고 이전 출시 메타데이터가 보존됐다. [최신 재조회 기록](store-1.4.0/app-store-connect-verification-2.json).

- 1.4.0 (2) Release 아카이브 및 App Store 배포용 로컬 IPA를 생성했다. 4개 번들 버전과 서명, Game Center 권한, 공지 JSON 및 사진 25장 원본 일치를 확인했다. [최신 빌드 검증 기록](store-1.4.0/build-verification-2.json).

- 전용 iPhone 18 Pro Max의 선택 UI 6/6, iPad Pro 13형(M5) 대표 UI 2/2, 새 소식 단위 20/20이 통과했다. 실제 캡처 34장을 [최신 갤러리](../design/phone-design-map/actual/whats-new-1.4.0-latest/index.html)에 보존한다. Duo 접힘·펼침은 다른 worktree의 저장소 시뮬레이터 실행권 점유로 이번 빌드 UI 및 T11·S05·S06·S10 캡처를 실행하지 못했다. 이전 빌드의 검증 기록은 아래에 보존한다.

## 1.4.0 (1) 공개 준비 기록

- 1.4.0 (1) Release 아카이브 및 App Store 배포용 로컬 IPA 내보내기가 통과했다. 아카이브와 배포용 IPA의 iOS 앱·iOS 위젯·Watch 앱·Watch 위젯 4개 버전이 모두 일치하고 공지 JSON·HEIC 18장의 원본 해시를 확인했다. 배포용 IPA는 152.09 MiB이며 네 번들의 Apple Distribution 서명, `get-task-allow=false`, 본 앱과 Watch의 Game Center entitlement 및 중첩 코드 서명을 검증했다. [빌드 검증 결과](store-1.4.0/build-verification.json). 기존 버전 JSON 바이트 보존, 69개 누적 ID, 63개 필수 문자열 키 및 118개 실제 원본 시안 링크, en·ko·ja와 문자열 카탈로그 포맷도 통과했다.
- 전용 iPhone 18 Pro Max의 선택 UI 14/14와 `WhatsNewManagerTests`·`WhatsNewStoreTests` 단위 20/20이 통과했다. 알림 T11, 목록 S05, 상세 S06의 8개 공지·18장 사진 확대와 복귀, 이력 S10 및 최대 글씨를 확인했다. iPad Pro 13형(M5) 3/3, Duo 접힘·펼침 각 2/2의 대표 경로도 통과했다. Duo 접힘 이력 펼침 캡처는 복귀 후 상태 확인을 추가해 1/1로 재촬영했다. 총 실제 화면 58장을 보존했고 6건의 활성 패널 readback에서 접힘 LCD, 펼침 LCD-1을 확인했다. 수치 힌지각은 측정하지 않았다. [실제 화면 및 출처](../design/phone-design-map/actual/whats-new-1.4.0/index.html).
- Watch 공지 목록은 없으며 Watch 앱·확장의 버전과 서명은 실제 배포용 IPA에서 확인했다. 실기기와 연결된 Watch의 섭취 전송 및 실제 Game Center 점수 게시는 이번 릴리스 공지 검증에서 수행하지 않았다.
- App Store Connect iOS 1.4.0 제출 준비 초안과 6개 언어 새 소식을 저장했다. 6개 저장값의 일치와 1.3.0 메타데이터 보존을 [재조회 기록](store-1.4.0/app-store-connect-verification.json)에서 확인했다. 바이너리 업로드 및 심사 제출은 수행하지 않았다.
