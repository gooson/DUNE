---
tags: [game-center, healthkit, running, indoor-running, 5k, timestamp, regression]
date: 2026-12-23
category: general
severity: important
related_files:
  - DUNE/Data/HealthKit/CompetitionEvidenceService.swift
  - DUNE/Domain/UseCases/CompetitionScoreCalculator.swift
  - DUNETests/CompetitionEvidenceServiceTests.swift
  - DUNETests/CompetitionScoreCalculatorTests.swift
  - DUNEUITests/Full/CompetitionUITests.swift
related_solutions:
  - docs/solutions/architecture/2026-12-21-game-center-competition-publication.md
---

# 운동 리그의 실내 5K 및 거리 표본 시간 정밀도

## Problem

프리시즌 시작 이후 15km를 달렸는데도 5K 타임이 나오지 않는 제보가 있었다. 운동 리그는 야외 여부가 명시된 러닝만 거리 표본을 조회했고, 두 표본의 시간이 정확히 붙어야 하나의 연속 구간으로 처리했다. 실제 계산기를 합성 15km 데이터로 실행했을 때 정상적인 연속 표본은 25:00을 반환했지만 표본 사이의 1ms 공백은 기록 없음으로 처리됐다. 사용자의 원본 HealthKit 표본은 확보하지 못했으므로 개인 기록의 누락 사유는 확정하지 않았다.

## Solution

- 실내·실외 구분을 달리기 5K 자격 조건에서 제거했다. 실내를 포함한 모든 `.running` 운동은 기존과 동일하게 운동·거리 표본의 기기 및 출처, 수동 기록 여부와 시간 범위를 검증한다.
- 시간 표본 사이 10ms 이하의 미세 공백은 표본에 기록된 거리만 이용하면서 경과 시간에 포함한다. `Date`의 현재 시각 표현에 따른 최대 1 ULP까지 허용한다. 긴 미확인 공백은 분리하고 겹친 표본과 총거리 기반 추산은 제외한다.
- 기존 주간 회차, 게시 동의, Game Center 순위표 ID를 사용하며 새로 읽은 적격 러닝의 최단 5km를 갱신한다. 같은 설치에서 이전 실외 전용 빌드로 돌아가면 이전 빌드가 실외 기준의 점수를 수정할 수 있으므로 새 규칙을 사용하려면 앱 업데이트가 필요하다.
- 연결 및 5K 카드와 점수 근거·순위의 영어·한국어·일본어 안내를 통일했다.

## Prevention

- 운동 종류를 추가할 때 거리 표본의 출처·연속성·회차 경계와 실제 사용자 경로의 인정 기준 문구를 같이 검토한다.
- 15km에 페이스 변화를 넣고 중간의 빠른 5km를 선택하는지, 0·1·10·11ms 및 1초 공백을 검증한다. 거리값을 추가하지 않고 경과 시간은 올림한다.
- 단일 총거리만 존재하는 운동과 불완전한 거리 조회 결과에 기존 보수적인 공개 기준을 유지한다. 하나의 거리 조회가 실패하면 그 주의 5K를 산출할 수 없다는 상태를 별도 후속 UX 과제로 본다.

## Lessons learned

운동 종류의 인정 기준과 표본 타임스탬프의 정밀도는 독립적인 문제다. 같은 종목을 먼저 정의한 뒤 기기별 실측 자료를 보존하고 시간 경계에 대한 테스트를 수행한다.

## Validation and announcement

- 수정 전과 수정 후의 실제 Domain 계산기를 합성 데이터로 실행했다. 수정 후에는 변동 페이스 15km의 가장 빠른 5km가 20:00(공백 없음), 20:01(1ms·10ms 공백), 11ms·1초 공백에서는 기록 없음으로 확인됐다.
- 실제 사용자가 볼 수 있는 기능 공지 후보. iPhone에서 운동 리그 → 5K 타임을 열면 검증 가능한 완료 실내·실외 러닝의 최단 5km 시간이 계산된다. 기기에서 거리·시간 표본을 읽을 수 있어야 한다.
- 전용 iOS 앱 빌드와 단위 58/58 통과. iPhone 4/4, iPad 3/3, Duo 접힘·펼침 각각 4/4, 총 15개 UI 통과. [실제 화면 22장](../../design/phone-design-map/actual/competition-indoor-five-k-2026-12-23/index.html)에는 캡처 원본과 AX 검증 출처를 연결했다. 실제 HealthKit 데이터와 Game Center 계정, 일본어 UI는 미확인이다.

일반 iPhone의 xcresult 원본은 추출 이후 Xcode의 보존 정책에 의해 정리됐다. 실제 PNG·AX와 attachment manifest, 선택 테스트 성공 결과 JSON은 실제 디자인맵에 보존했다.
