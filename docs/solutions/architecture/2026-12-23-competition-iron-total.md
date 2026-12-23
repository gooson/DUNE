---
tags: [game-center, swiftdata, strength, consent, deduplication, partial-evidence, localization]
date: 2026-12-23
category: solution
status: verified
severity: important
related_files:
  - DUNE/Domain/Models/Competition.swift
  - DUNE/Domain/UseCases/CompetitionScoreCalculator.swift
  - DUNE/Data/HealthKit/CompetitionEvidenceService.swift
  - DUNE/Presentation/Activity/Competition/CompetitionModel.swift
---

# 직접 입력한 세트 기록을 주간 운동 리그에 활용하기

## Problem

활동 시간과 달리기 거리 기반 리그에 중량 종목을 추가한다. 중량과 반복 횟수는 센서에서 검증한 값과 달리 사용자가 기록한 데이터다. HealthKit 조회와 로컬 운동 세트 조회의 성공 여부가 다를 수 있으며, 기존 리그 참가자가 새 종목의 미리보기를 확인하거나 공유를 철회할 때 기록 합계와 공개 상태가 일치해야 한다.

## Solution

- `CompetitionStrengthRecordStore`는 앱의 기존 SwiftData 컨테이너에서 현재 주간에 저장된 운동과 완료 세트를 조회한다. kg × 실제 반복 횟수만 사용하고 삭제 표식·중복 ID·유효하지 않은 값을 제외한다. 같은 ID의 유효한 복제본이 서로 충돌하면 해당 주차 집계를 보류한다. 백업만 존재하고 로컬에서 복구하지 않은 HealthKit 원본 세트는 집계하지 않는다.
- 계산한 정수 kg와 기여 세트 데이터를 분리한다. 이름·기록일·세트 정보는 기기 측 상세에만 사용한다. 중량의 실측을 주장하지 않고 직접 입력임을 표시한다.
- `CompetitionScores.canPreview`는 종목별 조회 가용성을 구분한다. 미리보기, 확인한 값, 새로 읽은 값이 모두 확인된 새 종목만 동의하도록 한다. 주간 활동·5K와 누적 중량 중 일부 조회가 실패해도 정상 조회한 종목은 계속 표시하고 제출할 수 있다.
- 누적 중량의 로컬 점수 조회는 기존 종목 참가 상태와 독립적이며, 원격 제출은 명시적 종목 공개 동의와 해당 회차 영수증으로 제한한다. 실제 기록이 모두 사라진 경우 현재 회차의 기존 제출만 0으로 정정하고 조회 실패는 기존 원격 점수를 덮어쓰지 않는다.
- 참가 전에도 합계를 기기에서 보고 공개 순위를 탐색할 수 있으며 처음 참가하는 사용자는 종목을 선택한 뒤 점수와 공개 범위를 확인한다. 읽기 전용 기기의 기존 동작과 Watch 주간 활동 요약을 유지한다.

## Prevention

- 저장소 오류, 정상 빈 세트, 기존 점수 삭제 및 상충하는 중복 ID를 별개로 검증한다.
- 기존 종목 동의의 자동 이전을 방지한다. 공개되지 않은 상태에서도 점수 미리보기의 재조회 및 이전 회차를 검증한다.
- Game Center에 보내는 값은 kg 정수만 허용하며 해당 서버 순위표의 회차·점수 범위·정정 정책을 실제 구성에서 확인한다.
- 승인된 언어별 종목명과 실제 앱의 화면을 대조하고, 합성 점수로 앱 화면을 검증한 증거와 실제 계정 게시를 구분한다.

## Verification

- 단위 테스트 76/76 통과 (소스 `cb269d1fb`). 실행 중 문서 변경으로 파이프라인 영수증의 상태는 실패였으나 XCTest의 종료 코드 0과 소스 불변성을 확인했다.
- 상세 화면에서 합성 접근성 요소가 하위 버튼의 식별자를 대체하던 문제를 컨테이너 `.contain`과 명시적 버튼 식별자로 해결했다 (`11b6ec4f0`). iPhone 실패 3개만 재시도하여 iPhone 11/11, iPad 3/3, Duo 접힘 및 펼침 각각 3/3 통과를 확인했다. 기존 접근성 컨테이너 규칙을 재사용해 새 규칙은 추가하지 않았다.
- [실제 디자인맵](../../design/phone-design-map/actual/competition-iron-total-2026-12-23/index.html)에 통과한 경로의 PNG·AX 53쌍과 소스/테스트 출처를 저장했다.
- Game Center 서비스 구성 상태는 [출시 체크리스트](../../releases/game-center-competition-release.md)에 기록한다. 실제 서비스 게시 확인은 남아 있다.
