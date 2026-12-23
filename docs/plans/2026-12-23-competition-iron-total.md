---
topic: 운동 리그 누적 중량
date: 2026-12-23
status: implemented
confidence: high
related_solutions:
  - ../solutions/architecture/2026-12-21-game-center-competition-publication.md
  - ../solutions/general/2026-12-23-competition-ranking-recovery.md
---

# 운동 리그 누적 중량

## Context

사용자가 승인한 Astra 시안에 따라 주간 활동과 5K 타임 옆에 누적 중량을 추가한다. 한국어 `누적 중량`, 영어 `Iron Total`, 일본어 `累計重量`를 사용한다.

## Requirements and approach

- 정규 리그와 동일한 한국 시간 월요일 00:00 기준. DUNE에 저장된 운동(동기화된 Watch 기록 포함)의 완료된 세트에서 kg 단위 중량 × 실제 반복 횟수를 더한다. 몸무게 추정, 미완료 세트 및 0/누락/유효 범위 밖 값은 제외한다. 기존 기록의 직접 입력 중량임을 표시한다.
- 저장된 세트 ID와 기록 ID로 중복을 방지하고 삭제 표식 및 미래 기록을 제외한다. 정수 kg 점수는 주간 합계를 한 번 반올림하며 카드에서 t와 kg를 표시한다. 원본 세트의 세부 정보는 기기 안에서만 사용한다.
- 주간 활동·5K의 HealthKit 조회와 누적 중량의 로컬 기록 조회를 분리하고, 점수/순위 공개는 기존 종목별 동의와 확인 절차를 재사용한다. 기존 동의에 새 종목을 자동 추가하지 않는다. 누적 중량 공개용 Game Center 순위표는 큰 값 우선, Most Recent Score를 사용한다.
- A25 새 종목 선택 및 점수, A28 운동별 기여/세트 내역, A26·A27 현재·친구·지난 순위와 상세, A29·A30 공개 동의 상태를 지원한다. 읽기 전용 iPad에서도 순위를 확인한다. Watch의 기존 주간 활동 요약 계약은 유지한다.
- 신규 서비스 요구사항과 App Store Connect 구성 및 실제 계정 검증을 출시 체크리스트에 남긴다. 명시적으로 요청되지 않은 스토어 심사 제출 및 배포는 하지 않는다.

## Affected files and steps

| Step | Files | Verification |
| --- | --- | --- |
| 1 | Competition.swift, CompetitionScoreCalculator.swift, CompetitionEvidenceService.swift, CompetitionModel.swift, DUNEApp.swift | 주간 경계, 중량×횟수, 중복·삭제·입력 검증·조회 실패·동의/게시 정정 단위 테스트 |
| 2 | CompetitionHubView, CompetitionScoreView, CompetitionComponents, CompetitionConsentView, CompetitionModel+Shared, Localizable.xcstrings, CompetitionMedals | 3종 탭과 동의, 점수 및 상세, 순위, 새 종목 선택과 기존 종목의 회귀, 카탈로그 포맷 검증 |
| 3 | CompetitionUITests, 레이아웃·통합 실제 디자인맵 | 대상 iPhone·iPad·Duo 접힘/펼침, 로컬 합성 점수, 참가 전/기록 없음 및 순위 상세 캡처 |
| 4 | 출시 체크리스트, 솔루션 문서 | 점수 공개 조건, 개인정보 범위, 서버 순위표와 실계정 상태 기록 |

## Edge cases and risks

- 기존 동의/영수증 디코딩과 타 종목 점수 불변성, 삭제·수정 후 재집계, 계정 변경 및 공개 철회, 중량 소수점, lb 입력의 저장 kg 변환을 확인한다.
- 데이터 없음과 조회 실패를 구분한다. 타사 HealthKit 단순 운동 요약에는 세트·중량의 근거가 없으므로 점수를 산출하지 않는다. HealthKit 백업에만 존재하고 로컬 복구되지 않은 기록은 집계 범위를 명시한다.
- Game Center 등록 전/서비스 불가 시 기기 기록과 실제 순위 수신 상태가 혼동되지 않도록 한다. 실제 외부 게시 여부를 합성 UI 테스트로 주장하지 않는다.
- 공개 점수는 kg 정수와 Game Center 계정으로 제한한다. 로컬 운동명, 날짜, 세트 및 개인 정보는 전송하지 않는다.

## Test strategy

- `CompetitionScoreCalculatorTests`, `CompetitionEvidenceServiceTests`, `CompetitionModelTests`, `CompetitionMedalAssetTests` 등 직접 영향 suite.
- `CompetitionUITests`의 종목/공개/랭킹/세트 상세/빈 기록, 기존 주간 활동·5K 대표 경로. 변경 범위 판정기 수신 결과와 실제 소비자를 확인해 선택한다.
- 전용 시뮬레이터 및 표준 실행기의 단일 실행 원칙, 문자열 포맷 변경 전/후/빌드 후 검사. 실제 캡처를 별도 디자인맵으로 관리한다.

## Announcement

공지 대상이다. 운동 리그 → 누적 중량에서 이번 주 중량 합계 확인, 공개 설정에서 참가, 순위 및 세트 근거 확인 경로의 실제 화면을 출시 자료에 반영한다.

## Verification results

- iOS 빌드 성공, 직접 영향 단위 테스트 76/76 통과. 단위 테스트의 실행 종료 코드는 0이었으나 실행 중 출시 문서가 수정되어 파이프라인 영수증은 실패로 기록되었다. XCTest 원본 결과와 코드 변경 범위를 확인했다.
- 전용 iPhone 11/11, iPad 3/3, Duo 접힘 3/3, 펼침 3/3 UI 경로를 통과했다. iPhone 상세·동의·빈 상태의 접근성 식별자 실패를 수정하고 해당 3개만 재실행했다.
- [실제 UI 53장 및 접근성 증거](../design/phone-design-map/actual/competition-iron-total-2026-12-23/index.html). DUNE의 테스트용 데이터로 확인했다. 최대 글자 크기, 누적 중량의 어두운 테마, 실물 기기와 실제 Game Center 게시 여부는 별도 검증이 필요하다.
- [Game Center 출시 체크리스트](../releases/game-center-competition-release.md)에 미등록 순위표 두 개와 구성 조건을 기록했다.
