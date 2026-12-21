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

시작 및 재시작은 월요일 00:00 UTC, 지속 및 재시작 기간은 모두 7일이다. 한국 시간은 월요일 오전 9시다. 5K의 점수 단위는 초로 정했다. 실제 Game Center elapsed-time 포맷의 단위 변환을 확인한 뒤 등록한다. 주간 활동 순위표를 주간 활동 Challenge에 연결한다. 각 구성에 영어·한국어·일본어 이름과 설명을 등록하고 Apple 검토 상태를 확인한다.

실제 건강 기반 점수의 제출은 `DUNE/Resources/Info.plist`의 `DUNEGameCenterCompetitionPublishingEnabled` 값이 `true`인 경우에만 열린다. 기본값은 `false`이다. 승인된 별도 테스트 빌드에서 합성 점수로 두 계정 검증을 마치고 아래 검토를 완료한 뒤 출시용 값을 갱신한다. 앱 UI 테스트의 명시적 DEBUG fixture는 외부 전송 없이 공개 동작을 확인한다.

- DUNE의 App ID(`com.raftel.dailve`) Game Center capability와 배포 서명 프로파일을 확인한다.
- 별도 테스트 계정 두 개에서 참가 동의, 현재 회차 제출·조회, 세계/친구 필터, 초대 후 초기 점수, 종료 시각 및 지난 회차 조회를 확인한다. 실계정 테스트에는 합성 운동 기록을 사용한다.
- 공개 중단 및 계정 변경 뒤 전송되지 않는 것을 확인하고, 과거 게시 점수의 삭제 요청 지원 경로와 실제 결과를 기록한다. 동일 주차의 새 유효 점수 정정도 확인한다.
- 같은 Game Center 계정의 iPhone 두 대에서 먼저 연결한 기기의 이번 회차 게시 기록을 다른 기기가 자동으로 덮어쓰거나 승계하지 않는지 확인한다. 동시 최초 제출은 GameKit이 원자적인 비교 후 쓰기를 제공하지 않는 제한이 있으므로 해당 확인을 별도 출시 조건으로 기록한다. 공유 중단은 설정한 iPhone에 적용된다.
- 사용자에게 표시하는 앱의 경쟁 데이터 전송과 전 세계 공개에 대해 Apple HealthKit 개인정보 보호 및 Game Center 이용 조건을 검토한다. 아래 개인정보 처리방침 변경안을 실제 공개 페이지와 App Store 개인정보 응답에 반영하고 출시한다.

## 개인정보 처리방침 변경안

운동 리그 참여는 선택 사항입니다. Game Center에 연결하고 공개할 종목을 선택한 경우 해당 종목의 계산한 점수 또는 달리기 경과 시간을 Game Center에 제출합니다. Game Center의 닉네임과 점수는 전체 Game Center 사용자에게 표시될 수 있습니다. 친구 순위 보기는 조회 범위만 바꿉니다.

DUNE은 운동 기록의 출처와 시간, 거리를 기기에서 확인하여 경쟁 점수를 계산합니다. 경쟁 서비스에는 운동 세부 기록, 위치, 심박수, 심박 변이도, 수면 정보가 제공되지 않습니다. 참여한 iPhone에서 운동 리그의 공개 설정을 끄거나 연결을 해제하면 해당 iPhone의 이후 점수 제출을 중지합니다. 이미 Game Center에 제출한 점수는 회차나 Apple의 데이터 처리 방식에 따라 계속 표시될 수 있습니다. 공개 결과의 삭제와 관련된 문의 경로는 실서비스 검증 뒤 안내에 추가합니다.

참고 [Apple Game Center 순위표 설정](https://developer.apple.com/help/app-store-connect/reference/game-center/leaderboards), [Game Center 공개 범위](https://support.apple.com/en-us/105022), [HealthKit 개인정보 보호](https://developer.apple.com/documentation/healthkit/protecting-user-privacy?changes=_3_6).

## 개발 검증 상태 (2026-12-21)

| 검증 | 결과 |
| --- | --- |
| iOS 단위 테스트 | 43개 통과 후 계정 격리·제출 경합 수정으로 CompetitionModel 20개 재검증 통과. 기존 시험과 겹치는 18개를 제외하면 총 45개 사례다. |
| watchOS 단위 테스트 | Watch 요약·철회 관련 2개 통과. |
| iPhone 18 Pro Max | 리그 UI 11개 경로 통과. 최종 순위 상세·공개 차단 2개 재검증 통과. |
| iPad Pro 13-inch (M5) | 읽기 전용 참여와 정규 순위 상세 2개 통과. |
| iPhone Duo | 접힘·펼침 각각 1개 통과. 각도 조회가 현재 Xcode에서 지원되지 않아 공식 활성 LCD 상태를 전후 확인했다. |
| Apple Watch Series 12 (46mm) | 운동 리그 카드 제목과 접근성 요소 확인. 두 차례 UI 검증에서 점수·순위를 함께 노출하는 단언 실패. 전체 카드 캡처 및 UI 통과 증거가 필요하다. |
| 실제 Game Center / 타사 HealthKit | 계정 로그인·실서버 점수 제출과 두 계정/두 기기 경쟁, 타사 앱의 실기기 운동 출처 확인은 미검증. |

테스트는 전용 시뮬레이터의 합성 기록에서 실행했다. [실제 디자인맵](../design/phone-design-map/actual/game-center-competition-2026-12-21/index.html)에 iPhone·iPad·Duo 캡처 40장과 Watch 실패 시점 PNG를 보존했다. 실제 점수 게시 기능은 Info.plist 기본값 `false`로 차단한다. Watch UI와 서비스 출시 검증이 완료될 때까지 PR을 초안 상태로 유지한다. iPad 다중 창의 실제 Game Center 인증 화면이 요청한 창에 나타나는지도 실서비스 확인 항목에 포함한다.
