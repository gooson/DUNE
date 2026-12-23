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

참가한 사용자가 주간 리그 알림을 켜면 iOS 알림 권한에 따라 일요일 12시(마감 12시간 전)와 월요일 00시(새 주 시작 및 지난주 결과 확인)에 알림을 받는다. 알림 기본값은 꺼짐이며, 한국 시간 기준을 표기했다. 참가 철회 및 알림 설정을 끄면 기존 예약을 제거한다. 알림을 누르면 운동 리그로 이동한다. 운동 완료 화면에는 이번 주 점수와 확인된 순위 또는 갱신 상태를 표시한다. 공지에는 [참여 흐름 레이아웃](../design/layout-map/competition-engagement.md)과 [실제 캡처](../design/phone-design-map/actual/competition-engagement-2026-12-22/index.html)를 연결한다.

## App Store Connect 구성

| 항목 | 프리시즌 ID | 정규 리그 ID |
| --- | --- | --- |
| 주간 활동 | `dune.test.activity.weekly.v1` | `dune.activity.weekly.v1` |
| 5K 타임 | `dune.test.run.5k.weekly.v1` | `dune.run.5k.weekly.v1` |
| 누적 중량 (Iron Total) | `dune.test.strength.total.weekly.v1` | `dune.strength.total.weekly.v1` |
| 대결 점수 | `dune.test.activity.weekly.challenge.score.v1` | `dune.activity.weekly.challenge.score.v1` |
| 친구 대결 | `dune.test.activity.weekly.challenge.v1` | `dune.activity.weekly.challenge.v1` |

사용자 승인에 따라 기존 테스트용 순위표를 모든 배포 채널 공통 프리시즌에 재사용한다. 정식 게시 설정을 활성화하고 테스트 설치별 분기를 제거했다. 프리시즌은 한국 시간 2026-12-22 03:01(UTC 12-21 18:01)부터 12-28 00:00(UTC 12-27 15:00)까지 140시간 59분이다. 정규 순위표는 12-28 00:00부터 168시간 단위로 매주 월요일 자정에 시작·종료되며, App Store Connect API로 여섯 순위표의 시작 시각·지속 기간·반복 규칙을 저장하고 재조회했다. 프리시즌 순위표를 앱에서는 지정된 최초 회차에만 사용하고, 다음 회차부터 정규 ID로 전환한다. 이전 회차 조회에는 해당 프리시즌 결과를 사용한다.

### 누적 중량 출시 준비

누적 중량 순위표 ID는 앱에 추가했다. App Store Connect에 순위표 구성과 제출을 검증하기 전에는 실제 Game Center 순위의 제공을 완료로 표시하지 않는다. 정규 순위표는 기존 리그와 같은 월요일 자정(한국 시간)부터 168시간 주기로 반복한다. 큰 점수가 먼저 오는 순서, Most Recent Score 방식, 정수 kg 표시와 범위 0–50,000,000으로 구성한다. 기존 공개 점수가 있는 회차에 모든 내역을 정정한 경우에는 0kg 정정을 허용하며 최초 빈 점수는 제출하지 않는다. 지정된 프리시즌 전체를 포함하는 회차를 등록할 수 없다면 앱은 해당 프리시즌의 외부 게시를 허용하지 않는다. 정규 첫 회차의 이전 결과가 아직 없는 상태도 검증한다.

2026-12-23 App Store Connect의 Game Center 상세와 leaderboard V2 목록을 GET으로 조회했다. 기존 여섯 순위표는 확인했으나 누적 중량 프리시즌과 정규 ID는 등록되지 않았다. 새 순위표의 등록·현지화 및 심사 상태는 별도의 출시 작업이다. [Apple 순위표 구성 기준](https://developer.apple.com/help/app-store-connect/configure-game-center/manage-leaderboards/)

표시명은 한국어 `누적 중량`, 영어 `Iron Total`, 일본어 `累計重量`이다. 실제 계정의 순위표 조회·점수 게시·하향 정정·0kg·다음 회차 전환을 출시 전 확인한다. 승인된 앱 화면의 [동작 시안](../design/layout-map/competition-iron-total-proposal.html)은 합성 기록을 사용한다. 공지에서는 Activity → 운동 리그 → 누적 중량으로 들어가 이번 주 점수 확인, 공개 참가 및 순위 확인을 설명한다.

사용자가 명시적으로 참여하고 공개할 종목을 선택해야 제출하며, 기존 테스트 동의는 정식 공개 동의로 이전하지 않는다. App Store Connect의 1.3.0 초안에는 Game Center가 활성화되어 있고 App ID에도 `GAME_CENTER` capability가 등록되어 있다. 연결된 기존 1.3.0 (1) 빌드에서 App Store Connect가 서명 entitlement 누락을 보고했으므로 새 빌드가 필요해 프로젝트 빌드 번호는 1.3.0 (2)로 올렸다. [정규 순위표와 대결 설정](https://appstoreconnect.apple.com/apps/6759668686/distribution/gamecenter)

실제 두 계정 간 점수 제출·친구 대결, 타사 HealthKit 기록 및 공개 철회·개인정보 정책 검증은 아직 남아 있다. 기존 개발 검증은 아래 기록 참조.

1.3.0 (2) 업로드 후에도 앱 심사 항목 추가 시 `STATE_ERROR.BUILD_INDICATES_GAME_CENTER_DISABLED`가 발생했다. 실제 배포 IPA의 iPhone 앱 서명과 배포 프로파일에는 Game Center entitlement가 포함돼 있었다. Watch 동반 App ID에는 capability가 등록되지 않았고 Watch entitlement도 누락돼 있었다. Watch App ID의 capability를 활성화하고 재조회했으며, Watch 타깃의 entitlement와 GameKit 연결을 추가하고 빌드 번호를 3으로 올렸다. 새 빌드의 배포 서명과 App Store Connect 심사 항목 추가 결과를 확인한다.

## 개인정보 처리방침 변경안

운동 리그 참여는 선택 사항입니다. Game Center에 연결하고 공개할 종목을 선택한 경우 해당 종목의 계산한 점수 또는 달리기 경과 시간을 Game Center에 제출합니다. Game Center의 닉네임과 점수는 전체 Game Center 사용자에게 표시될 수 있습니다. 친구 순위 보기는 조회 범위만 바꿉니다. 친구 대결의 선택적 참여를 켜면 별도 Game Center 순위표에 주간 활동 점수를 제출합니다. 대결은 해당 회차의 최고 점수를 유지하므로 이후 기록이 정정되더라도 이미 반영된 최고 점수는 낮아지지 않을 수 있습니다.

DUNE은 운동 기록의 출처와 시간, 거리를 기기에서 확인하여 경쟁 점수를 계산합니다. 경쟁 서비스에는 운동 세부 기록, 위치, 심박수, 심박 변이도, 수면 정보가 제공되지 않습니다. 참여한 iPhone에서 운동 리그의 공개 설정을 끄거나 연결을 해제하면 해당 iPhone의 이후 점수 제출을 중지합니다. 이미 Game Center에 제출한 점수는 회차나 Apple의 데이터 처리 방식에 따라 계속 표시될 수 있습니다. 공개 결과의 삭제와 관련된 문의 경로는 실서비스 검증 뒤 안내에 추가합니다.

누적 중량은 동기화된 Watch 운동을 포함하여 기기에 저장된 DUNE의 직접 입력 중량과 실제 반복 횟수의 합계로 계산합니다. 공개 동의한 경우에 한해 정수 kg 합계만 Game Center에 제출하며 운동명, 각 세트의 중량·반복 횟수, 세트 ID, 개별 기록 시각은 기기에 남습니다. 기존 종목의 공개 동의가 누적 중량 공개에 자동으로 적용되지 않습니다.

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

테스트는 전용 시뮬레이터의 합성 기록에서 실행했다. [실제 디자인맵](../design/phone-design-map/actual/game-center-competition-2026-12-21/index.html)에 성공한 테스트의 52개 화면과 이전 Watch 실패 시점 PNG 3개를 보존했다. Watch 크라운과 콘텐츠에서 시작하는 일반·빠른 스와이프, 운동 시작 복귀를 확인했고 최신 main 통합 후 iPhone 리그 진입도 재검증했다. 기존 검증 당시에는 sandbox 앱 설치로 게시를 제한했다. 현재 사용자 요청에 따라 모든 채널에서 공통 리그를 사용하며 실제 두 계정 검증과 Game Center 심사는 아직 완료되지 않았다. iPad 다중 창의 실제 Game Center 인증 화면이 요청한 창에 나타나는지도 실서비스 확인 항목에 포함한다.
