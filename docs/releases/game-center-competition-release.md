---
tags: [release, game-center, competition, privacy, app-store-connect]
date: 2026-12-21
category: plan
status: draft
---

# 운동 리그 출시 설정 및 확인

## 공지 대상

운동 리그 추가는 새 기능 공지 대상이다. App Store Connect의 Game Center 구성 및 실제 계정 검증을 마친 빌드에서 안내하며 실제 앱 화면을 사용한다. 기존 Activity의 배지 컬렉션 아래 운동 리그 카드에서 시작하면 Game Center 연결과 공개할 종목 선택으로 이어진다. iPhone에서 참여하고 iPad에서 순위를 확인하며 Watch에서는 최근 동기화한 자신의 주간 순위와 점수를 본다.

## 주간 리그 참여 안내

Today의 이번 주 운동 리그 카드를 눌러 Game Center에 연결하고 공개할 종목을 선택한다. 카드의 닫기 버튼을 누르면 같은 UTC 주차에는 다시 표시하지 않는다. 설정 → Game Center에서도 연결 상태와 운동 리그 진입점, 주간 리그 알림을 확인할 수 있다.

참가한 사용자가 주간 리그 알림을 켜면 iOS 알림 권한에 따라 일요일 21시(마감 12시간 전)와 월요일 09시(새 주 시작 및 지난주 결과 확인)에 알림을 받는다. 알림 기본값은 꺼짐이며, 한국 시간 기준을 표기했다. 참가 철회 및 알림 설정을 끄면 기존 예약을 제거한다. 알림을 누르면 운동 리그로 이동한다. 운동 완료 화면에는 이번 주 점수와 확인된 순위 또는 갱신 상태를 표시한다. 공지에는 [참여 흐름 레이아웃](../design/layout-map/competition-engagement.md)과 [실제 캡처](../design/phone-design-map/actual/competition-engagement-2026-12-22/index.html)를 연결한다.

## App Store Connect 구성

| ID | 형식 | 정렬 | 제출 방식 | 반복 |
| --- | --- | --- | --- | --- |
| `dune.activity.weekly.v1` | 정수 | 높은 점수 우선 | Most Recent Score | 7일 |
| `dune.run.5k.weekly.v1` | 경과 시간, 초 단위 제출과 표시 확인 | 낮은 기록 우선 | Most Recent Score | 7일 |
| `dune.activity.weekly.challenge.score.v1` | 정수, 가려진 순위표 | 높은 점수 우선 | Best Score | 7일 |

시작 및 재시작은 월요일 00:00 UTC, 지속 및 재시작 기간은 모두 7일이다. 한국 시간은 월요일 오전 9시다. 5K는 초 단위 제출 및 경과 시간 표시를 사용한다.

### App Store Connect 등록 상태 (2026-12-21)

사용자 승인 후 [DUNE Game Center](https://appstoreconnect.apple.com/apps/6759668686/distribution/gamecenter)에 갱신형 순위표 세 개를 생성하고 설정을 읽어 확인했다. 최초 시작일은 2026-12-28 09:00 GMT+9 (00:00 UTC)이다. 주간 활동은 최근 점수·높은 점수순·1~700, 5K는 최근 점수·낮은 기록순·1~604800초, 대결 전용은 최고 점수·높은 점수순·1~700 및 가려진 순위표다. 세 순위표 모두 한국어, 영어(미국), 일본어 현지화를 저장했고 상태는 제출 준비 중이다.

[`dune.activity.weekly.challenge.v1` 도전 과제](https://appstoreconnect.apple.com/apps/6759668686/distribution/gamecenter/challenges/9942dd8c-488e-491e-be82-9bd6dca7e1cd)를 생성하고 동일 3개 언어와 [기본 메달 이미지](../design/layout-map/game-center-challenge-art.jpg)를 저장했다. App Store Connect는 최근 점수 순위표 연결을 거절했고, 사용자 승인에 따라 대결 전용 최고 점수 순위표를 만들었다. 도전 과제에 연결된 순위표, 반복 가능 끔 및 제출 준비 중 상태를 다시 열어 확인했다. 앱 버전 적용 및 심사 제출은 진행하지 않았다. [대결 순위표 선택에 대한 Apple 문서](https://developer.apple.com/documentation/gamekit/choosing-a-leaderboard-for-your-challenges)

정식 배포의 실제 건강 기반 점수 제출은 `DUNE/Resources/Info.plist`의 `DUNEGameCenterCompetitionPublishingEnabled` 기본값 `false`로 차단한다. 사용자가 먼저 머지하고 내부 TestFlight에서 테스트하도록 승인하여 `DUNEGameCenterCompetitionTestPublishingEnabled`를 `true`로 설정했다. StoreKit의 검증된 동일 앱 sandbox AppTransaction이 확인된 설치에서만 테스트 점수 전송을 허용하며 종목과 대결의 별도 공개 동의를 유지한다. 테스트 동의와 제출 영수증은 `CompetitionTest` 디렉터리에 분리 저장한다. 앱 UI 테스트의 명시적 DEBUG fixture는 외부 전송 없이 공개 동작을 확인한다.

### 이번 주 실서버 테스트 구성

App Store Connect에서 이미 지난 2026-12-21 오전 9시로 순위표 시작일을 설정하려는 시도가 거절됐다. 정규 순위표는 12월 28일 오전 9시로 유지하고 사용자 승인 후 테스트용 갱신형 순위표를 별도로 생성했다. 첫 회차는 12월 21일 23:00 KST (14:00 UTC)부터 12월 28일 09:00 KST (00:00 UTC)까지 154시간이다. 앱은 해당 주차의 12월 21일 09:00부터 확인된 운동 점수를 계산하며 23:00 이후에 테스트 순위표에 전송한다.

| 테스트용 ID | 제출 규칙 | 재시작 간격 |
| --- | --- | --- |
| `dune.test.activity.weekly.v1` | 최근 점수, 높은 점수 우선, 1~700 | 7일 |
| `dune.test.run.5k.weekly.v1` | 최근 시간, 낮은 기록 우선, 1~604800초 | 7일 |
| `dune.test.activity.weekly.challenge.score.v1` | 최고 점수, 높은 점수 우선, 1~700, 가려짐 | 154시간 |

`dune.test.activity.weekly.challenge.v1`은 대결 전용 테스트 순위표에 연결했고 반복 가능 끔, 한국어 현지화 및 메달 이미지를 저장했다. Apple은 간격이 있는 갱신형 순위표에는 도전 과제를 연결할 수 없으므로 대결 전용은 지속 기간과 재시작 간격을 같게 했다. 테스트 순위표 3개의 한국어 현지화를 저장했다. 12월 28일 09:00 이후 TestFlight 빌드는 자동으로 기존 정규 순위표 ID를 사용한다. 테스트 첫 회차의 이전 결과는 정규 회차로 전송하지 않는다.

사용자 배포 예정인 1.3.0 버전에 사전 테스트를 위한 Game Center 활성화 및 구성 연결이 필요하다. TestFlight 업로드와 배포는 사용자가 진행하고, 정식 심사를 제출하기 전에 테스트용 구성 요소를 심사 대상에서 제외한다.

- DUNE의 App ID(`com.raftel.dailve`) Game Center capability와 배포 서명 프로파일을 확인한다.
- 별도 테스트 계정 두 개에서 참가 동의, 현재 회차 제출·조회, 세계/친구 필터, 대결 전용 동의·최고 점수·초대 후 초기 점수, 종료 시각 및 정규 지난 회차 조회를 확인한다. 실계정 테스트에는 합성 운동 기록을 사용한다. 첫 테스트 회차 시작 후 TestFlight 1.3.0 빌드에서 실서버 검증을 진행한다.
- 공개 중단 및 계정 변경 뒤 전송되지 않는 것을 확인하고, 과거 게시 점수의 삭제 요청 지원 경로와 실제 결과를 기록한다. 동일 주차의 새 유효 점수 정정도 확인한다.
- 같은 Game Center 계정의 iPhone 두 대에서 먼저 연결한 기기의 이번 회차 게시 기록을 다른 기기가 자동으로 덮어쓰거나 승계하지 않는지 확인한다. 동시 최초 제출은 GameKit이 원자적인 비교 후 쓰기를 제공하지 않는 제한이 있으므로 해당 확인을 별도 출시 조건으로 기록한다. 공유 중단은 설정한 iPhone에 적용된다.
- 사용자에게 표시하는 앱의 경쟁 데이터 전송과 전 세계 공개에 대해 Apple HealthKit 개인정보 보호 및 Game Center 이용 조건을 검토한다. 아래 개인정보 처리방침 변경안을 실제 공개 페이지와 App Store 개인정보 응답에 반영하고 출시한다.

## 개인정보 처리방침 변경안

운동 리그 참여는 선택 사항입니다. Game Center에 연결하고 공개할 종목을 선택한 경우 해당 종목의 계산한 점수 또는 달리기 경과 시간을 Game Center에 제출합니다. Game Center의 닉네임과 점수는 전체 Game Center 사용자에게 표시될 수 있습니다. 친구 순위 보기는 조회 범위만 바꿉니다. 친구 대결의 선택적 참여를 켜면 별도 Game Center 순위표에 주간 활동 점수를 제출합니다. 대결은 해당 회차의 최고 점수를 유지하므로 이후 기록이 정정되더라도 이미 반영된 최고 점수는 낮아지지 않을 수 있습니다.

DUNE은 운동 기록의 출처와 시간, 거리를 기기에서 확인하여 경쟁 점수를 계산합니다. 경쟁 서비스에는 운동 세부 기록, 위치, 심박수, 심박 변이도, 수면 정보가 제공되지 않습니다. 참여한 iPhone에서 운동 리그의 공개 설정을 끄거나 연결을 해제하면 해당 iPhone의 이후 점수 제출을 중지합니다. 이미 Game Center에 제출한 점수는 회차나 Apple의 데이터 처리 방식에 따라 계속 표시될 수 있습니다. 공개 결과의 삭제와 관련된 문의 경로는 실서비스 검증 뒤 안내에 추가합니다.

참고 [Apple Game Center 순위표 설정](https://developer.apple.com/help/app-store-connect/reference/game-center/leaderboards), [Game Center 공개 범위](https://support.apple.com/en-us/105022), [HealthKit 개인정보 보호](https://developer.apple.com/documentation/healthkit/protecting-user-privacy?changes=_3_6).

## 개발 검증 상태 (2026-12-21)

| 검증 | 결과 |
| --- | --- |
| iOS 단위 테스트 | 기존 43개 및 CompetitionModel 28개 통과. 최신 TestFlight 게시 정책·동의 격리·테스트 회차 경계 검증을 포함한 CompetitionModel·CompetitionScoreCalculator·CompetitionEvidenceService 47개 통과. 빌드 결과의 테스트 활성화 `true`, 정식 배포 활성화 `false` 확인. |
| watchOS 단위 테스트 | Watch 요약·철회 관련 2개 통과. |
| iPhone 18 Pro Max | 리그 UI 12개 개별 경로 통과. 친구 대결 추가 후 영향 경로 7/7 재검증 통과. 공개 동의, 종목 선택, 대결 해제·재동의, 실제 제출 차단, 기록 없음·오프라인, 시스템 오류와 배지 진입을 확인했다. 최신 main `8a20e77c0` 통합 후 주간 활동 리그 진입·순위·상세 UI를 다시 통과했다. |
| iPad Pro 13-inch (M5) | 읽기 전용 참여와 정규 순위 상세 2개 통과. |
| iPhone Duo | 접힘·펼침 각각 2개 개별 경로 통과. 최신 대결 동의·철회·재참여 테스트도 두 패널에서 통과했다. 공식 활성 LCD 상태를 전후 확인했다. |
| Apple Watch Series 12 (46mm) | 기존 운동 시작 복귀 및 시즌 미션 시작 2개 통과. 디지털 크라운 1개, 일반·빠른 터치 스와이프 왕복 및 직접 운동 시작 1개 통과. 420/700·128위와 동기화 시각이 표시된 전체 카드 및 첫 운동 복귀를 캡처했다. |
| 실제 Game Center / 타사 HealthKit | App Store Connect 순위표 3개·도전 과제 및 현지화 저장 확인. Game Center 실서버 점수 제출과 두 계정/두 기기 경쟁, 타사 앱의 실기기 운동 출처 확인은 미검증. |

테스트는 전용 시뮬레이터의 합성 기록에서 실행했다. [실제 디자인맵](../design/phone-design-map/actual/game-center-competition-2026-12-21/index.html)에 성공한 테스트의 52개 화면과 이전 Watch 실패 시점 PNG 3개를 보존했다. Watch 크라운과 콘텐츠에서 시작하는 일반·빠른 스와이프, 운동 시작 복귀를 확인했고 최신 main 통합 후 iPhone 리그 진입도 재검증했다. 테스트용 게시 활성화는 검증된 sandbox 앱 설치로 제한한다. 사용자 요청에 따라 실서버 경쟁 검증 이전에 PR을 머지하도록 변경했다. 공개 App Store 출시는 실제 두 계정 검증과 개인정보 보호·Game Center 심사가 완료된 뒤 진행한다. iPad 다중 창의 실제 Game Center 인증 화면이 요청한 창에 나타나는지도 실서비스 확인 항목에 포함한다.
