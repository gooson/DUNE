---
topic: competition-indoor-five-k
date: 2026-12-23
status: implemented
confidence: high
related_solutions: [2026-12-21-game-center-competition-publication]
related_brainstorms: []
---

# 운동 리그 실내 5K 기록

## Context

프리시즌 시작 이후의 15km 운동에서 5K 기록이 보이지 않았다. 사용자가 실내 달리기도 같은 종목에 포함하도록 요청했다. 현재 HealthKit 조회는 실외로 명시된 운동만 거리 근거를 읽는다. 기존 계산기로 15km 연속 표본은 25:00, 표본 사이에 1ms 공백이 반복되는 경우는 기록 없음으로 재현했다. 실제 사용자 표본은 미확인이다.

## Requirements and approach

- HealthKit의 달리기 운동은 실내·실외 구분에 관계없이 거리 근거를 검증한다. 기존 출처·수동 입력·중복·주차·속도·경과 시간 기준을 적용한다. 위치 메타데이터가 없는 달리기도 동일하게 검증한다.
- 시간 표본의 10ms 이하 정밀도 차이는 거리 추정 없이 경과 시간에 포함한다. 중복 및 그 이상의 미확인 공백은 기존 기준을 적용한다. 단일 총거리와 평균 페이스에서 계산한 5K는 인정하지 않는다.
- iPhone의 기존 리그에서 이전에 저장된 적격 운동도 새로 계산한다. 동일 종목 ID와 공개 설정을 사용한다.
- 기존 연결 화면 및 5K 점수 카드·근거 문구를 수정하고 한국어 및 일본어 카탈로그와 실제 화면맵을 갱신한다.

## Affected files and steps

| Step | Files | Verification |
|---|---|---|
| 1 | CompetitionEvidenceService.swift, CompetitionScoreCalculator.swift | 달리기 자격, 15km 최단 5km, 1ms 차이, 1초 공백, 거리 총합, 기간 경계 테스트 |
| 2 | CompetitionComponents.swift, CompetitionHubView.swift, CompetitionScoreView.swift, Shared/Resources/Localizable.xcstrings | 번역 포맷·manual 검사, 5K 리그 및 연결 화면 확인 |
| 3 | CompetitionUITests.swift, docs/design/layout-map/competition-engagement.md, 실제 디자인맵 | A25 연결/기록, A26 순위·지난 결과, A27 순위 상세, A28 점수 근거의 변경 문구 및 현재 점수 경로. iPhone·iPad·Duo 접힘/펼침 중 실제 확인 가능한 전용 기기 |
| 4 | docs/solutions 및 이 계획 | 변경 검토, 검증 증거, 공지 여부 |

## Edge cases and risks

- 실내 거리 총합만 저장한 운동은 5km 경계를 증명할 수 없다. 운동별 시간·거리 표본이 필요하다.
- 미확인 긴 표본 공백, 중복, 비정상 속도, 수동 기록은 배제한다. 미세 공백에는 거리값을 추가하지 않는다.
- 주차를 넘긴 운동은 해당 회차에 포함되는 표본만 사용한다. 실내 기록을 새로 읽으므로 이전에 제출한 시간보다 빠른 기록이 있으면 기존 갱신 경로를 탄다.
- 같은 설치에서 이전 버전으로 돌아가면 이전 앱의 실외 전용 기준으로 다시 점수를 정정할 수 있다. 현재 버전이 기존 점수 기록을 다시 계산하는 업그레이드 경로를 지원하며 이전 앱의 계산 변경은 새 배포본의 범위를 벗어난다.
- 실제 HealthKit·Game Center 계정은 합성 데이터 검증으로 입증할 수 없다. 현재 기기에서 물리 데이터 확인 가능성을 조사한다.

## Testing strategy

- iOS CompetitionEvidenceServiceTests, CompetitionScoreCalculatorTests, CompetitionModelTests의 관련 selector.
- iOS UI에서 연결 안내와 5K 점수 및 설명 텍스트를 검증하고 실제 캡처를 갱신한다. 변경되지 않은 Watch UI는 직접 영향 없음.
- `swift scripts/format-xcstrings.swift --check --check-manual`을 변경 전/후 및 빌드 후 수행한다.
- 새 기능 공지 대상. 쉬운 시작 경로는 운동 리그 → 5K 타임, 실내 달리기를 완료한 뒤 기존 기록 자동 계산. 실제 화면 증거가 준비될 때 공지 소재에 반영한다.

## Verification results

- iOS 빌드 및 CompetitionEvidenceService·CompetitionScoreCalculator·CompetitionModel 단위 58/58 통과.
- iPhone 4/4, iPad 3/3, Duo 접힘 4/4, 펼침 4/4. 한국어 실제 캡처 22장과 활성 패널 전후 상태는 [캡처 출처](../design/phone-design-map/actual/competition-indoor-five-k-2026-12-23/capture-index.json).
- 실제 HealthKit·Game Center 계정과 일본어 UI는 미검증.
