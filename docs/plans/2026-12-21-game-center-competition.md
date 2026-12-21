---
topic: Game Center 기반 운동 경쟁
tags: [game-center, gamekit, healthkit, competition, activity, privacy, achievements]
date: 2026-12-21
category: plan
status: approved
confidence: medium
related_solutions: []
related_brainstorms: [2026-10-29-running-map-sharing-achievements.md]
---

# DUNE 운동 경쟁 설계

기준 소스는 `e1aede140`이다. 사용자가 `/run`으로 [Astra 조작형 화면 시안](../design/layout-map/game-center-competition-proposal.html)을 구현 대상으로 승인했다. 시안의 화면·점수에는 합성 데이터를 사용했다. 실제 Game Center 설정 및 두 테스트 계정의 왕복 검증은 별도로 기록한다.

실행 범위는 iPhone의 참여·제출, iPad의 조회, Watch의 최소 순위 요약이며, 승인 시안의 주간 활동 및 5K 종목을 적용한다. 개발 시 Game Center 구성 미등록이나 통신 실패는 실제 상태 그대로 표시한다. 공개 정책 및 실서비스 검증이 완료되지 않은 상태는 별도 출시 조건으로 남긴다. 로컬 테스트는 새 경쟁 계산·상태 모델·Watch 요약의 정확한 unit selector와 iPhone/iPad/Duo/Watch의 새 동작 및 실제 디자인 캡처로 범위를 정한다.

## Context

DUNE은 이미 HealthKit 운동 조회, 개인 신기록, 운동 배지, 세계·국가별 시즌 미션을 제공한다. Game Center를 경쟁 서비스로 채택해 Apple 계정의 게임 프로필, 친구, 세계 순위, 반복형 순위표, 대결 초대 및 업적을 연결한다. DUNE에서 기록한 운동과 다른 앱에서 Apple 건강에 제공한 운동이 동일한 참여 규칙을 적용받는다.

- Activity의 개인 신기록·성취 영역에 경쟁 허브를 연결한다. 기존 네 탭의 소유권을 보존한다.
- iPhone에서 참여, 공유 설정, 종목 선택, 순위 및 친구 대결을 제공한다. iPad는 넓은 영역으로 같은 경로를 구성하며, Watch에서는 iPhone이 최근 동기화한 점수와 내 순위를 확인한다.
- 현재 저장소의 `DUNE/project.yml`과 세 앱 entitlement에는 HealthKit이 등록되어 있다. Game Center capability 및 GameKit 연결은 새로 필요하다.

## Requirements

### 출시 종목 제안

| 종목 | 산정 규칙 | 순위표 방식 | 참여 범위 |
| --- | --- | --- | --- |
| 주간 활동 | 매일 30분 목표, 100점 상한. 주간 최대 700점 | 반복 7일, 높은 점수 우선, 최근 제출 | 확인 가능한 완료 운동 |
| 주간 5K | 한 번의 야외 달리기에서 연속 5km의 최소 경과 시간 | 반복 7일, 짧은 기록 우선, 최근 제출 | 신뢰할 수 있는 거리·시간 근거가 있는 달리기 |
| 시즌 미션 | 같은 기간·같은 미션 집합의 획득 배지 수 | 후속, 고정 이벤트 기간 | 사용자가 선택한 운동 미션 |
| 걸음 수·사이클·계단·근력 | 종목별 별도 기준 및 출처 검증 | 후속 | 각 종목에 적합한 기록 |

주간 순위 기준은 Game Center에 등록된 UTC 월요일 00:00의 시작일과 7일 지속 기간이다. 모든 참가자가 같은 순간에 시작하고 종료하며, UI에는 참가자의 현지 시각으로 변환한 종료 일시를 표시한다. 예를 들어 한국에서는 월요일 오전 9시가 기준이다. 공통 일일 경계를 넘는 운동은 확인 가능한 활동 시간으로 분할하고 겹치는 시간은 한 번만 인정한다. 정지 구간을 재구성할 자료가 부족한 경계 교차 운동은 확인 가능한 기여 시간만 인정한다.

활동 점수는 정수 `floor(min(100, 인정 운동 초 / 1800 × 100))`의 7일 합이다. 예를 들어 24분은 80점, 30분과 60분은 각각 100점이다. 하루별 점수는 같은 공통 시간대 경계에 따라 계산한다. 사용자는 운동량을 늘리지 않고 꾸준히 참여할 수 있다. 순위 동률은 플랫폼 결과를 따르며 같은 점수의 사용자를 임의로 앞세우지 않는다.

5K는 경과 시간(정지 포함)으로 비교한다. `CardioWorkoutDetailQuery`에서 운동별 거리 표본과 구간 정보를 가져와 실제 5km 경계를 계산한다. 전체 운동 평균 페이스, 단일 총거리 샘플에서 추산한 5km 시간, 실내 트레드밀은 이 종목에서 제외한다. 동일 운동의 중복이나 연속 거리 근거의 공백·급증을 검증할 수 없는 경우 제출하지 않는다. 동일 주차에서 보유한 유효 기록의 최솟값을 산출하므로 더 느린 운동이 추가되더라도 기존 최선의 기록을 보존한다. Game Center의 시간 점수 단위와 표시 형식은 먼저 테스트한다.

### 친구 대결과 성취

- 친구 대결에 별도로 동의한 참가자의 점수는 가려진 7일 반복형 최고 점수 순위표(`dune.activity.weekly.challenge.score.v1`)에 제출한다. 일반 주간 활동 순위표는 최근 점수 방식으로 정정할 수 있다. Apple은 최근 점수 순위표의 대결 연결을 허용하지 않아 2026-12-21 사용자 승인으로 별도 순위표를 생성했다. 대결은 반복 가능을 끈 한 주차 경쟁으로, 회차 내 최고 점수는 이후 하향 정정되지 않는다. 초대 후 초기 점수, 현재 회차 종료 및 시스템 진입에서 동의 상태를 두 테스트 계정으로 검증한다.
- 경쟁 화면은 친구·세계 범위를 전환하고, 내 순위와 점수, 선두 및 주변 참가자를 보여 준다. 친구 범위는 Game Center의 조회 필터다.
- `SeasonalMissionHubView` 및 기존 배지 획득 상세로 연결한다. 초기 경쟁 순위와 기존 개인 보상은 각자 현재의 의미를 유지한다. Game Center 업적 연동은 사용자가 명시적으로 선택한 운동 성취에 한해 후속 검토한다.
- 주간 종료 뒤 직전 참가 회차의 Game Center 결과로 종료 상태를 표시한다. Game Center가 이전 참가 회차를 조회할 수 있는 최대 30일을 고려하고, 이후에는 조회 가능 여부를 확인해 표시한다.

### Privacy 및 공개 동의

- Game Center 인증과 순위 점수 공개는 각각 사용자의 행동으로 시작한다. 종목별 공개 스위치 초기값은 꺼짐이다. 현재 주차의 이전 운동을 반영할 경우 첫 제출 전 집계 범위와 제출할 값, 공개 대상(전체 Game Center 사용자)을 명시한다.
- HealthKit의 권한은 앱에서 읽기 위한 별도 권한이다. 경쟁 점수 전송에는 전용 동의를 적용한다. 계정·기기 변경 및 동의 버전 변경도 확인한다.
- 전송 필드는 종목 ID, 산출한 정수 점수, `GKLocalPlayer`뿐이다. GameKit `context`는 `0`으로 고정한다. 원본 운동 ID, 구체적인 운동 내역과 출처, 심박수, HRV, 수면, 스트레스, 체중, 위치, GPS 경로는 경쟁 서비스에서 사용하지 않는다.
- Game Center에 게시된 닉네임과 점수는 모든 Game Center 사용자에게 공개될 수 있다. DUNE의 친구 필터가 점수의 공개 범위를 제한한다고 설명할 근거는 없다.
- 공유 끄기·Game Center 로그아웃·권한 불확실 상태에서 신규 제출과 재시도를 중지하고 대기 점수를 삭제한다. 게시된 점수의 삭제·기한 만료·사용자 요청 절차를 Apple 정책 및 지원 경로에 따라 검증한다. 기존 점수가 즉시 사라진다고 표시할 수 있는 조건은 실제 읽기 결과로 확인한다. App Store Connect의 부정 기록 조정 기능은 그 용도와 조건에 맞춰 사용한다.
- 개인 건강 정보는 iCloud/CloudKit 공개 DB나 자체 랭킹 서버에 저장하지 않는다. Game Center에 전송하는 건강 정보 기반 점수에 대한 Apple 정책 적합성, 개인정보 정책 업데이트 및 삭제 처리 가능성을 실제 데이터 전송 전 출시 검토 항목으로 둔다. 앱 내 참여 동의를 포함한 검토는 Apple 승인 가능성을 대신하지 않는다.

## Approach

```mermaid
flowchart LR
    A[DUNE · Apple Watch · 외부 운동 앱] --> B[(HealthKit)]
    B --> C[운동 증거 조회 및 중복·출처 검증]
    C --> D[주간 활동 점수 · 5K 기록 계산]
    D --> E{해당 계정과 종목의 공개 동의}
    E -->|동의| F[GameKit 점수 제출]
    F --> G[(Game Center)]
    G --> H[DUNE 순위 · 친구 대결 · Watch 요약]
    E -->|미동의| I[기기 내 미리보기]
```

| 접근 | 장점 | 결정 |
| --- | --- | --- |
| Game Center 순위·친구·대결 | 기존 Apple 계정과 기본 경쟁 인프라 사용, 별도 서버 운영 부담 절감 | 채택 |
| HealthKit과 기기 내 점수 계산 | 기존 조회 코드 재사용, 여러 운동 앱의 기록 활용, 공개 필드 최소화 | 채택 |
| DUNE 자체 경쟁 서버 | 서버 검증, 상세 지역 및 팀 경쟁, 이력·삭제 제어 확장 가능 | 후속 기능 요구에 맞춰 재평가 |

### Game Center 설정 초안

| 필드 | 주간 활동 | 주간 5K |
| --- | --- | --- |
| ID 후보 | `dune.activity.weekly.v1` | `dune.run.5k.weekly.v1` |
| 형식 | 정수 점수 | 경과 시간 |
| Score Submission Type | Most Recent Score | Most Recent Score |
| 정렬 | High to Low | Low to High |
| 기간·재시작 | 각 7일 | 각 7일 |
| Challenge 연결 | 지원 환경에서 이번 주 활동 대결 | 검증 후 후속 대결 |

Most Recent Score는 HealthKit에서 기록이 삭제 또는 수정되어 양의 유효 집계가 감소하는 상황을 반영한다. 점수 없음·기록 취소를 전송할 숫자로 임의 변환하지 않는다. 실제 점수 철회와 회차 전환 동작은 사전에 확인한다. 설정 ID는 출시 이후 수정이 제한되므로 후보 이름과 점수 단위를 확정한 뒤 GameKit 구성과 App Store Connect를 연결한다.

### 데이터 처리

1. `GKLocalPlayer` 인증 결과와 기기 내 경쟁 공개 설정을 조회한다. Game Center 계정에 연결된 동의의 유효성을 확인한다.
2. 서버에서 조회한 활성 `GKLeaderboard` 시작·종료 범위를 사용한다. 공통 기간과 현재 시각의 완료 운동만 확인한다.
3. `WorkoutQueryService`의 조회 로직을 활용하되 원본 `HKWorkout`의 출처·기기·`HKMetadataKeyWasUserEntered` 및 운동 시간 검증에 필요한 내부 정보를 경쟁 전용 증거에 포함한다. 현행 요약의 `isFromThisApp`만으로 기록의 신뢰도를 판단할 수 없다. 여러 앱에서 기록한 경우 원본 식별자와 종목·시간 중첩으로 중복 기여를 제한한다. 기기 수동 입력, 미래 기록, 무효 거리·시간, 기록 근거가 부족한 항목은 순위에서 제외한다.
4. `SeasonalMissionEvaluator`의 시간 병합, 근접 중복 제거 및 미확인 데이터 처리 규칙을 참고해 범위 집계 함수를 공통으로 검증한다. 개인 미션과 경쟁 종목의 인정 조건은 각 모델에서 명시한다. 일반 운동 기록·기존 배지의 판정도 현재의 규칙을 따른다.
5. HealthKit 배경 갱신·운동 완료·삭제 및 앱 포그라운드 복귀로 경쟁 점수를 재계산한다. 첫 버전은 공개 동의가 저장된 iPhone에서 순위 제출을 직렬화하고 iPad·Watch는 조회/미러링을 적용한다. 같은 계정의 기존 원격 점수와 이 iPhone의 성공 영수증이 불일치하면 이번 회차 자동 덮어쓰기를 보류한다. Game Center가 원자적인 비교 후 쓰기를 제공하지 않아 두 iPhone의 동시 최초 제출은 출시 전 검증 항목이다. 공개 중단은 해당 동의를 저장한 iPhone에 적용한다.
6. 활성 occurrence 객체와 제출 시점의 인증·동의·기간을 다시 확인한 후 `GKLeaderboard`의 반복 순위표 제출 API로 전송한다. `(gamePlayerID, leaderboardID, occurrenceStart, score)` 기준으로 성공 receipt를 저장해 중복 요청을 제한한다. Game Center ID는 내부 비교 용도로만 사용하며 로그·외부 서비스로 전송하지 않는다. 이전 주차에 갱신을 완료하지 못한 점수를 다음 주차로 넘겨 제출하지 않는다.
7. `GKLeaderboard.loadEntries`로 친구·세계 범위, 내 항목과 총 참가자 수를 조회한다. 성공 시점·점수·순위를 구분하여 표시한다. Watch는 기존 `WatchSessionManager`/`WatchConnectivityManager`로 최소 요약(내 순위·점수·갱신 시각)만 미러링한다. 동의 철회 또는 계정 바뀜을 수신하면 캐시를 제거한다.

### 화면 및 상태 계약

| 진입/화면 | 주요 콘텐츠 및 행동 |
| --- | --- |
| Activity의 경쟁 카드 | 이번 주 내 점수, 순위·종료까지 남은 시간, 대결 진입 |
| 경쟁 허브 | 주간 활동·5K 종목, 현재 및 종료 회차, 대결 상태, 배지 컬렉션 진입 |
| 순위 상세 | 친구·세계 범위, TOP 3, 내 순위 고정, 주변 순위, 집계 규칙, 갱신 시각 |
| 친구 대결 | 시스템 Challenge 진입, 초대 대기·진행·완료 결과 |
| 공개 동의 및 설정 | Game Center 연결, 전역 공개 설명, 종목별 참여 선택, 점수 미리보기, 공개 중단 |
| 빈/실패 상태 | 운동 근거 없음, 순위 출처 조회 불가, 오프라인·지연, 로그인 제한, 연결 해제, 마감 |
| iPad·Watch | iPad는 목록과 상세에 넓은 레이아웃 활용. Watch는 내 활동 점수, 순위, 갱신 상태 중심 |

실제 배치 및 문구는 [Astra 시안](../design/layout-map/game-center-competition-proposal.html)에서 확인한다. 시안의 모든 샘플 인물, 순위와 상태는 합성 데이터이다.

## Affected Files

새 파일명은 계획 단계의 후보이며 사용자가 승인한 배치와 실제 코드 구조에 맞춰 구현 단계에서 확정한다.

| File | Change Type | Description |
| --- | --- | --- |
| `DUNE/project.yml`, `DUNE/Resources/DUNE.entitlements` | Modify | GameKit 설정, capability, 읽기·공개 설명 |
| `DUNE/Domain/Models/Competition.swift` | New | 종목 규칙, 공통 기간, 참여 상태, 순위 및 제출 값 |
| `DUNE/Domain/UseCases/CompetitionScoreCalculator.swift` | New | 주간 목표 점수·5km 검증·시간 경계 집계 |
| `DUNE/Data/HealthKit/WorkoutQueryService.swift`, `CardioWorkoutDetailQuery.swift` | Modify | 경쟁용 제한적 조회 및 출처 검증 |
| `DUNE/Data/GameCenter/GameCenterCompetitionService.swift` | New | 인증, 순위/챌린지 조회, 점수 제출, 오류 처리 |
| `DUNE/Data/Persistence/` | Modify | 계정별·종목별 공개 설정, 제출 receipt와 최소 로컬 캐시 |
| `DUNE/App/DUNEApp.swift` 및 `DUNE/Data/HealthKit/HealthKitObserverManager.swift` | Modify | 의존성 연결, 기존 이벤트에 따른 점수 갱신 |
| `DUNE/Presentation/Activity/ActivityView.swift`, `ActivityDetailDestination.swift` | Modify | 기존 Activity 소유 내비게이션과 경쟁 카드 |
| `DUNE/Presentation/Activity/Competition/` | New | 경쟁 화면과 동의·설정·대결 상태 |
| `DUNE/Presentation/Life/SeasonalMissionHubView.swift`, `DUNE/App/ContentView.swift` | Evaluate/Modify | 기존 배지 연결 및 시스템 진입점, 공통 내비게이션 반영 |
| `DUNE/Data/WatchConnectivity/WatchSessionManager.swift`, `DUNEWatch/WatchConnectivityManager.swift` | Modify | 최근 내 순위의 최소 미러링 |
| `Shared/Resources/Localizable.xcstrings` 등 실제 Shared/Watch 카탈로그 | Modify | UI·권한 문구, 다국어 및 Xcode 포맷 검증 |
| `DUNE/Resources/PrivacyInfo.xcprivacy`, 공개 개인정보 정책, App Store Connect | Evaluate/Modify | 새 공개 기능 데이터 처리와 시스템 노출 정보 |
| `DUNETests/`, `DUNEUITests/`, `DUNEWatch*Tests/` | Add targeted | 승인 범위의 모델·제출·화면 검증 |
| `docs/design/layout-map/`, `docs/design/phone-design-map/actual/` | Update | 승인 배치 기록과 영향 기기 실제 캡처 |

## Implementation Steps

1. Game Center 로컬 개발 구성 및 두 테스트 계정으로 API feasibility를 확정한다. 순위 기간, 시간 단위, 점수 수정, 앱 간 계정 전환 및 종료 회차, 친구 초대·대결 초기 점수, 공유 철회 및 삭제 흐름을 합성 점수로 검증하고 정책 검토 내용을 기록한다.
2. 경쟁 기간·주간 활동 점수의 Domain 계산과 HealthKit 증거 조회를 구현한다. 출처·중복·삭제·지연 기록에 대한 unit selector를 통과시킨다. 신뢰 가능한 5K 증거 확보 여부를 별도 selector로 검증한다.
3. 동의 저장소, 인증, 순위 조회 및 제출을 연결한다. 시스템 호출은 service의 테스트 대역과 로컬 Game Progress Manager로 확인한다. 디버그 모드는 지난 회차 접근을 제공하지 않으므로 실제 테스트 계정으로 그 범위를 별도 확인한다.
4. 승인한 Activity 진입과 순위·설정·대결 화면을 구현한다. iPhone, iPad와 해당 Duo 크기에서 실제 라이트·다크 캡처 및 조작 검증을 수행한다.
5. Watch 요약, 기존 배지 연결, 연결 해제, 오프라인 및 재시도 표시를 구현한다. 영향 Watch 캡처와 로그아웃 후 캐시 제거 등을 확인한다.
6. 개인정보 정책과 App Store Connect Game Center 구성 검토를 완료한다. 테스트 계정 간 실제 순위 왕복, 참여 해제 및 삭제 관련 기능을 확인한 뒤 출시 후보를 준비한다. 사용자에게 보이는 기능 공지에는 실제 캡처, 사용 경로와 참가 설정 설명을 준비한다.

## Edge Cases

| Case | Handling |
| --- | --- |
| 건강 읽기 권한 미허용·기록이 없는 상태를 구별하기 어려움 | 미확인 점수 및 갱신 상태로 표시하고 0점 자동 제출 보류 |
| DUNE + Garmin/Strava 등에서 같은 운동 제공 | 검증 가능한 원본 ID·종목·시간 중첩을 이용하여 중복 보상 제한 |
| 수동으로 추가하거나 수정한 운동 | 경쟁 인정 규칙으로 필터 처리, 누락된 출처 정보의 수용 여부는 사전 검증 |
| 오프라인 또는 Watch 데이터 지연 | 최근 확인한 순위와 갱신 시각 표시, 다음 활성 구간에서 재계산·재시도 |
| 운동 삭제, 점수 정정 | 같은 주차 내 유효한 최근 점수 제출, 유효 기록 소멸 시 삭제 절차·만료 여부 처리 |
| UTC 주차 경계, DST 및 여행 | UTC 고정 구간 및 정확한 timestamp 집계, 현지 종료 시각 변환 |
| 주 중간 첫 참여·친구 초대 | 현재 주차 데이터 공개 범위 안내, 동일 UTC 주차 기준, 마감 노출 |
| 다른 Game Center 계정·공유 철회 | 계정별 동의 재확인, 대기 제출과 캐시 삭제, 이전 계정 점수 누출 방지 |
| 순위표 미승인·계정 제한 | 참여 가능 시점 안내, 기존 운동 기능 계속 사용 |
| 회차 종료 전에 제출 실패 | 미등록 상태로 표시, 다음 회차에 지난 점수 혼합 방지 |

## Testing Strategy

- Unit: 0·24·30·60분, 700점 상한과 7일 경계, 자정 교차 및 DST, 중복 기록·잘못된 입력·수동 기록·삭제, 5km 거리 연속성·정지 시간·정확한 경계, 순위 캐시 및 동의 취소·계정 전환·실패 재시도와 만료 검사.
- Integration: GameKit 서비스 대역으로 scope, `GKLeaderboard` occurrence와 점수 제출 순서, 실패 응답, 인증 수명 및 재시도 확인. 로컬 Debug Mode는 Game Progress Manager의 합성 데이터에 사용한다.
- 실제 연결: 별도 테스트 Game Center 계정 2개로 순위, 개별 기록 정정, 세계·친구 조회, 대결 초대·마감, 공개 중단 이후 상태를 readback한다. HealthKit 자동 동기화가 늦어지는 경우도 포함한다.
- UI: 합성 데이터로 승인된 화면 레이아웃과 접근성, 동의의 모든 결과, 비어 있는 상태, 친구/세계 전환, 대결 및 종료 상태를 영향 기기 기준으로 확인한다. 실제 앱 캡처는 구현 단계에서 갱신한다.

## Risks

| Risk | Impact | Mitigation |
| --- | --- | --- |
| 건강에서 산출한 점수의 Game Center 전송 정책 | 높음 | 건강·피트니스 기능 목적 명시, 종목별 전역 공개 동의, 최소 전송, Apple 검토 |
| 순위 공개 해제 및 과거 점수 삭제 | 높음 | Apple의 허용된 삭제·철회 절차 확인, 최신 상태를 사용자에게 정확히 노출 |
| HealthKit 원본 입력 조작 및 서로 다른 기기 정확도 | 중간 | 출처 검증·범위 검증·중복 제거·상한, 측정 방식별 종목 구분. 클라이언트 기반 검증의 한계를 고려하여 소규모 친선 경쟁부터 시작 |
| 주간 마감과 늦게 수신되는 건강 기록 | 중간 | 활성 occurrence 범위 확인, 점수 제출 시점 안내, 종료 회차 readback |
| 여러 기기에서 서로 다른 점수 전송 | 중간 | 하나의 승인된 제출 기기, 계정별 보호 및 기기 변경 검증 |
| Game Center 연동 시 Apple Games에서 앱 노출 가능 | 중간 | 실제 App Store 분류·Apple Games 표시 영향 검토 |

## Confidence Assessment

Game Center의 순위 API 및 비게임 헬스 앱 출시 사례는 확인됐다. DUNE에는 집계·배지·Watch 연동을 재사용할 수 있는 기반이 있다. 건강 기반 점수 공유 세부 정책, 삭제 절차 및 실제 대결 시작·종료의 동작은 아직 검증해야 하므로 출시 판단의 확신은 중간이다.

## Sources

- Apple [HealthKit 개요](https://developer.apple.com/documentation/healthkit), [개인정보 보호](https://developer.apple.com/documentation/healthkit/protecting-user-privacy?changes=_3_6), [App Review Guidelines 5.1.3](https://developer.apple.com/app-store/review/guidelines/)
- Apple [Game Center 설정](https://developer.apple.com/documentation/gamekit/initializing-and-configuring-game-center?changes=_5), [순위표 설정](https://developer.apple.com/help/app-store-connect/reference/game-center/leaderboards), [반복형 순위](https://developer.apple.com/documentation/gamekit/creating-recurring-leaderboards?changes=_9_5&language=objc), [대결에 사용할 순위표 선택](https://developer.apple.com/documentation/gamekit/choosing-a-leaderboard-for-your-challenges?changes=______7)
- Apple [Game Center 점수·공개 범위](https://support.apple.com/en-us/105022), [점수와 참가자 관리](https://developer.apple.com/help/app-store-connect/configure-game-center/manage-scores-and-players), [Apple Developer Program License Agreement](https://developer.apple.com/support/terms/apple-developer-program-license-agreement/)
- 출시 사례 [PaceBoard](https://apps.apple.com/us/app/paceboard-run-walk-tracker/id6760393602), [StepTracker](https://apps.apple.com/gb/app/step-tracker-fitness-pedometer/id714439468), [Stair Master Climber](https://apps.apple.com/us/app/stair-master-climber-fitness/id1626599699), [Apple Watch 활동 경쟁](https://support.apple.com/en-lamr/guide/watch/apd68a69f5c7/watchos)
