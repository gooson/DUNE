---
tags: [release, game-center, competition, privacy, app-store-connect]
date: 2026-12-21
category: plan
status: draft
---

# 운동 리그 출시 설정 및 확인

## 공지 대상

운동 리그 추가는 새 기능 공지 대상이다. App Store Connect의 Game Center 구성 및 실제 계정 검증을 마친 빌드에서 안내하며 실제 앱 화면을 사용한다. 기존 Activity의 배지 컬렉션 아래 운동 리그 카드에서 시작하면 Game Center 연결과 공개할 종목 선택으로 이어진다. iPhone에서 참여하고 iPad에서 순위를 확인하며 Watch에서는 최근 동기화한 자신의 주간 순위와 점수를 본다.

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

실제 건강 기반 점수의 제출은 `DUNE/Resources/Info.plist`의 `DUNEGameCenterCompetitionPublishingEnabled` 값이 `true`인 경우에만 열린다. 기본값은 `false`이다. 승인된 별도 테스트 빌드에서 합성 점수로 두 계정 검증을 마치고 아래 검토를 완료한 뒤 출시용 값을 갱신한다. 앱 UI 테스트의 명시적 DEBUG fixture는 외부 전송 없이 공개 동작을 확인한다.

- DUNE의 App ID(`com.raftel.dailve`) Game Center capability와 배포 서명 프로파일을 확인한다.
- 별도 테스트 계정 두 개에서 참가 동의, 현재 회차 제출·조회, 세계/친구 필터, 대결 전용 동의·최고 점수·초대 후 초기 점수, 종료 시각 및 지난 회차 조회를 확인한다. 실계정 테스트에는 합성 운동 기록을 사용한다. 최초 회차가 2026-12-28 00:00 UTC에 시작하기 전에는 실제 회차 제출 검증이 남는다.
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
| iOS 단위 테스트 | 기존 43개 및 최종 CompetitionModel 28개 통과. 기존 시험과 중복된 18개를 제외하면 총 53개 사례다. 최신 main `4c2dec8e9` 통합 뒤 핵심 CompetitionModel·CompetitionScoreCalculator·CompetitionEvidenceService 44개를 다시 통과했다. |
| watchOS 단위 테스트 | Watch 요약·철회 관련 2개 통과. |
| iPhone 18 Pro Max | 리그 UI 12개 개별 경로 통과. 친구 대결 추가 후 영향 경로 7/7 재검증 통과. 공개 동의, 종목 선택, 대결 해제·재동의, 실제 제출 차단, 기록 없음·오프라인, 시스템 오류와 배지 진입을 확인했다. 최신 main `8a20e77c0` 통합 후 주간 활동 리그 진입·순위·상세 UI를 다시 통과했다. |
| iPad Pro 13-inch (M5) | 읽기 전용 참여와 정규 순위 상세 2개 통과. |
| iPhone Duo | 접힘·펼침 각각 2개 개별 경로 통과. 최신 대결 동의·철회·재참여 테스트도 두 패널에서 통과했다. 공식 활성 LCD 상태를 전후 확인했다. |
| Apple Watch Series 12 (46mm) | 기존 운동 시작 복귀 및 시즌 미션 시작 2개 통과. 디지털 크라운 1개, 일반·빠른 터치 스와이프 왕복 및 직접 운동 시작 1개 통과. 420/700·128위와 동기화 시각이 표시된 전체 카드 및 첫 운동 복귀를 캡처했다. |
| 실제 Game Center / 타사 HealthKit | App Store Connect 순위표 3개·도전 과제 및 현지화 저장 확인. Game Center 실서버 점수 제출과 두 계정/두 기기 경쟁, 타사 앱의 실기기 운동 출처 확인은 미검증. |

테스트는 전용 시뮬레이터의 합성 기록에서 실행했다. [실제 디자인맵](../design/phone-design-map/actual/game-center-competition-2026-12-21/index.html)에 성공한 테스트의 52개 화면과 이전 Watch 실패 시점 PNG 3개를 보존했다. iPhone의 7개 UI 테스트는 XCTest와 표준 UI 결과 JSON에서 통과했다. 실행 중 Watch 테스트 전용 코드가 변경되어 상위 전체 워크트리 receipt는 무효화되었으며 iPhone 앱 코드와 해당 UI 테스트는 동일했다. Duo와 최종 Watch 스와이프 테스트는 상위 pipeline까지 통과했다. 크라운은 동일한 Watch 앱 코드에서 통과했다. 자동 아래 스와이프 이벤트의 시작 y=24는 시스템 내비게이션 영역이므로 실제 카드 안쪽 스와이프로 복귀를 검증했다. 실제 점수 게시 기능은 Info.plist 기본값 `false`로 차단한다. 실제 계정과 출시 검증이 남아 PR은 초안 상태로 유지한다. iPad 다중 창의 실제 Game Center 인증 화면이 요청한 창에 나타나는지도 실서비스 확인 항목에 포함한다.

## 12월 28일 실제 경쟁 검증 준비

첫 회차가 시작되는 2026-12-28 오전 9시 KST 이후 합성 운동 기록과 별도 Game Center 테스트 계정 두 개가 준비된 전용 테스트 빌드에서 위 App Store Connect 체크리스트를 실행한다. 동일 계정의 두 기기 및 타사 운동 기록 출처 확인도 함께 진행한다. 당시 최신 main과 PR head, 회차 시작 및 구성 상태를 다시 확인한다. 사용자 개인 건강 기록 대신 승인된 합성 기록을 사용하고, 앱 버전 적용·서비스 공개 및 배포에 필요한 검증 결과를 별도 기록한다.
