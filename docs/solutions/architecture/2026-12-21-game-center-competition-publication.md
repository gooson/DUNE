---
tags: [game-center, gamekit, healthkit, competition, privacy, concurrency, watch-connectivity, navigation]
date: 2026-12-21
category: solution
status: draft
severity: important
related_files:
  - DUNE/Domain/UseCases/CompetitionScoreCalculator.swift
  - DUNE/Data/HealthKit/CompetitionEvidenceService.swift
  - DUNE/Data/GameCenter/GameCenterCompetitionService.swift
  - DUNE/Presentation/Activity/Competition/CompetitionModel.swift
  - DUNE/Presentation/Activity/ActivityDetailDestination.swift
  - DUNEWatch/WatchConnectivityManager.swift
---

# HealthKit 기반 Game Center 운동 리그의 점수·공개 상태 일관성

## Problem

순위에 건강 기록을 활용하려면 동일 운동의 중복 집계, 시간 경계, 기록 출처, 사용자 동의와 외부 게시 상태가 일관되어야 한다. 각 종목의 검증 방법은 다르고, Game Center의 비동기 응답과 Watch 동기화는 계정 전환 및 철회 뒤에도 도착할 수 있다.

검증 과정에서 5K 거리 근거에 따라 주간 활동의 중복 판정 결과가 바뀌는 경우, 점수 정정 전에 시작한 순위 조회가 정정 이후의 화면을 덮어쓰는 경우, Watch 재시작으로 예전 공개점수가 복원될 수 있는 경우를 확인했다. Activity의 중첩 내비게이션에서는 상세 이동이 실패했고 다중 창이 이전 계정의 순위 상세를 보관할 수 있었다.

## Solution

| 구현 | 변경 |
| --- | --- |
| CompetitionScoreCalculator, CompetitionEvidenceService | UTC 주차·일일 100점 상한과 근거가 확인된 운동만 계산한다. 주간 활동과 5K의 중복 판정을 분리하고 거리 조회 실패의 영향을 종목 단위로 제한한다. |
| GameCenterCompetitionService, CompetitionParticipationStore | Game Center 계정·기기별 명시적 동의를 저장한다. Most Recent Score 제출 전에 원격 값과 해당 설치의 지난 제출 영수증을 비교한다. 기본 배포 설정은 실제 점수 제출을 차단한다. |
| CompetitionModel | 계정 변경 시 세대 UUID를 변경하고 비동기 응답을 검사한다. 정정 성공 후 세계·친구 순위 요청 ID를 다시 발급한다. |
| WeeklyActivityChallenge | Apple 도전 과제에는 Best Score 순위표가 필요하다. 일반 리그의 최근 점수와 별도의 가려진 최고 점수 순위표를 사용한다. 주간 활동 동의에 추가 동의를 받고 미리보기 확인 후 제출하며, 서버에서 현재 회차의 점수를 다시 읽은 뒤 해당 도전 과제 초대를 열 수 있다. |
| ActivityDetailDestination | Activity 루트에서 세부 화면을 연다. 순위 상세 경로에는 세대·행 ID·종목·범위·회차만 보관하고 현재 캐시에서 실제 데이터를 해석한다. |
| WatchCompetitionSnapshot, WatchConnectivityManager | 최근 확인된 점수·순위·동기화 시각을 전달한다. 철회 시각을 보관하고 재시작 시 이전 context를 복원하지 않는다. |
| CarouselHomeView | 리그 카드의 실제 콘텐츠 위치를 사용해 빠른 터치 제스처가 카드를 지나치는 경우 정렬한다. 제스처 시작 시 화면에 표시 중인 리그에서는 운동 카드로 스크롤할 수 있다. |

## Prevention

- 같은 운동 기록 집합을 종목 선택 조합·입력 순서·거리 조회 실패 상태로 각각 실행해서 활동 점수의 불변성을 확인한다.
- 새 계정 로그인, 동의 철회, 회차 전환 뒤 과거 비동기 응답과 순위 상세 경로가 해석되지 않는지 확인한다.
- Game Center 인증의 일시적 실패·시간 초과·사용자 취소 후에는 계정에 연결된 공개 동의, 제출 영수증 및 알림 선택이 보존되는지 확인한다. 유효한 계정을 확인할 수 없는 동안 이전 순위 캐시와 Watch 요약을 제거하고 제출을 중단한다.
- 제출 중에 별도 순위 조회를 먼저 완료시키고 제출 완료 후 두 scope와 Watch 값이 새 점수로 갱신되는지 확인한다.
- Watch에서 철회된 context가 재실행 후에도 복원되지 않도록 영속 철회 기준을 검사한다.
- Watch 화면 전체의 자동 아래 스와이프는 시스템 내비게이션 영역에서 시작할 수 있다. 실제 합성 이벤트 좌표를 확인하고 스크롤 콘텐츠에서 시작하는 터치와 디지털 크라운으로 리그의 전체 표시, 첫 운동 복귀 및 직접 시작을 검사한다.
- 대결 동의 철회와 재동의, 기록 하향 정정, 제출 실패 및 읽기 실패를 각각 검증한다. 같은 회차에서 대결만 끄고 켜면 이전 최고 점수 제출 영수증을 유지한다. 주간 활동 철회와 계정 변경 시 영수증을 제거한다.
- 화면 이동은 기존 tab의 내비게이션 소유권을 유지한다. 실제 XCTest에서 버튼 tap과 목적지 식별자를 연결해 검증한다.
- 공개를 활성화하기 전에 App Store Connect의 회차·정렬·포맷, 실제 두 계정 및 같은 계정의 두 iPhone, Apple의 건강 기반 점수 사용 조건을 검증한다.

## Lessons Learned

### Game Center 인증 수명 (2026-12-23)

운동 리그의 자동 인증 실패 시 참가 상태를 삭제하는 경로와 수동 인증 시작 시 기존 참가자가 초기화되는 경로가 있었다. 연결 이력을 점수 공개 동의와 독립적으로 기억하고, 앱 재실행·활성화·리그 진입 또는 늦게 도착한 GameKit 인증 응답에서 같은 계정임을 확인한 뒤 기존 상태를 재개하도록 변경했다. 읽기 전용 연결도 같은 절차로 복원한다. 명시적 연결 해제나 다른 계정의 확인은 기존 계정의 공개 동의를 철회한다. 실패하거나 취소한 직후의 HealthKit 알림은 연결을 다시 시작하지 않는다.

`GameCenterCompetitionService`는 인증 결과를 수신하는 핸들러를 유지하고, 현재 인증된 플레이어가 있으면 연결을 즉시 재사용한다. 자동 인증에서 받은 로그인 화면은 수동 연결까지 보류하며 일반 연결은 15초, 실제 로그인 화면이 열린 경우에는 120초의 대기 시간을 적용한다. [Apple의 인증 흐름](https://developer.apple.com/documentation/gamekit/authenticating-a-player)에서 설명하는 여러 번의 핸들러 호출과 계정 상태 변경을 고려한 방식이다.

리뷰 후에는 인증 대기 실패가 반환되기 전에 도착한 유효 플레이어 응답을 연결에 반영하며 UIKit이 화면 표시를 확인한 뒤에만 장시간 대기를 적용한다. 인증이 끊기는 순간 종목·대결 공개 또는 알림을 해제해도 저장된 권한을 축소하며, 다시 인증할 때까지 추가 동의는 받지 않는다. 순위 조회 전용 연결도 인증 실패 화면에서 명시적으로 해제할 수 있다.

최종 리뷰 수정 후 전용 iPhone 18 Pro Max(iOS 27.3)에서 CompetitionModel 및 Game Center 인증 서비스 단위 테스트 44개가 통과했다. 실제 UI는 iPhone 4개, iPad 2개, Duo 접힘·펼침 각각 2개로 총 10개가 통과했으며, 앱 재실행 후 동의 복원과 연결 해제 유지까지 확인했다. Duo는 비활성 디스플레이 캡처 실패를 Full 플랜으로 해결했고, 펼침은 전용 앱 실행 후 내부 LCD-1 활성 상태를 전후 조회했다. [실제 화면 26장과 출처](../../design/phone-design-map/actual/competition-authentication-2026-12-23/index.html)를 등록했다. 합성 서버 점수 초기화에 따른 재실행 캡처의 게시 충돌 안내와 실제 Apple 계정 인증 미검증 범위도 출처에 기록했다.

GameKit의 Most Recent Score에는 원자적 비교 후 쓰기가 없다. 여러 기기의 동시 최초 제출은 실제 계정 및 운영 정책 검토가 필요하다. 공개 철회 후 이미 게시된 회차 결과를 지우는 범위도 Game Center 서비스에 달려 있다. 정식 배포 점수 전송은 출시 검증이 완료될 때까지 차단하며 사용자 승인에 따라 검증된 TestFlight 설치에서만 테스트 게시를 허용한다.

갱신형 순위표의 최초 시작일을 과거로 설정할 수 없다. 첫 테스트 회차의 서버 시작은 주차 중간으로 따로 등록하고 종료를 정규 주차 끝으로 맞춘다. TestFlight에서 해당 주차에만 테스트 순위표를 조회하고 서버 시작·기간·다음 시작을 검사한 뒤 월요일 기준 운동 기록을 계산한다. 다음 정규 주차부터 기존 순위표를 조회한다. 테스트 동의와 영수증은 정식 배포용 저장소에서 분리한다.

App Store Connect에서 최근 점수 순위표에 도전 과제를 연결하려는 시도가 거절됐다. 도전 과제의 별도 최고 점수 정책을 동의 화면에서 설명하고, 일반 리그의 정정과 대결 최고 점수를 독립적으로 유지한다.

실제 화면 캡처와 설정 체크리스트는 [운동 리그 출시 설정](../../releases/game-center-competition-release.md) 및 [실제 디자인맵](../../design/phone-design-map/actual/game-center-competition-2026-12-21/index.html)에 함께 기록한다.
