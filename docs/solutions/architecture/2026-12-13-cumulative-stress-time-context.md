---
tags: [cumulative-stress, hourly-snapshots, healthkit, charts, workout-overlap, visual-audit]
category: architecture
date: 2026-12-13
severity: important
related_files:
  - DUNE/Domain/Models/CumulativeStressDay.swift
  - DUNE/Presentation/Dashboard/Components/CumulativeStressDayChart.swift
  - DUNE/Presentation/Dashboard/Components/CumulativeStressDayEvidence.swift
  - DUNEUITests/Full/CumulativeStressDayUITests.swift
related_solutions:
  - docs/solutions/architecture/2026-11-02-cumulative-stress-detail-redesign.md
  - docs/solutions/general/2026-11-21-reference-r09-stress-source-evidence.md
---

# 누적 스트레스 저장 이력과 운동 시간 맞추기

## Problem

T05의 일간 기록은 최근 30일 지표를 저장한 시간 단위 스냅샷이다. 선택한 시간에 어떤 운동이 있었는지와 어떤 원자료를 확인할 수 있는지 한 화면에서 읽기 어려웠다. 공용 스냅샷 행의 `createdAt`은 여러 지표가 함께 갱신되는 시각이어서 과거 스트레스 점수의 평가 시각으로 사용할 수 없다.

## Solution

| 경로 | 사용 규칙 |
|---|---|
| `CumulativeStressDay`와 `ScoreRefreshService.fetchStressHistory` | 휴대폰의 현지 날짜와 시간 슬롯에 저장 점수를 그대로 둔다. 점수 0과 공백을 구분한다. 점수가 없는 시간에는 연결선을 그리지 않는다. |
| HealthKit 운동 조회 | 운동의 시작·종료 시각을 읽고 반개방 구간으로 비교한다. 자정을 넘는 운동은 하루 안에서 겹친 부분을 그린다. 초록 막대의 강조 부분이 선택 구간과 실제로 겹친 시각이다. |
| HRV 참고 기록 | 조회 가능한 해당 시간대의 심박 변이 측정값과 시각, 기록 앱, 알려진 기기를 표시한다. 개별 원자료의 채택 여부와 수신 시각은 확인 가능한 값으로만 채운다. |
| T05 차트와 T27 기록 근거 | 차트와 시간 메뉴가 같은 선택을 공유한다. 근거 화면에서 돌아오면 같은 시간에 머문다. 자정과 앱 활성화 때 다시 읽고, 여전히 존재하는 시간만 선택을 유지한다. |

공백을 비롯한 상태, 운동 시간과 겹친 시간, 접근 가능한 선택의 배치는 [화면 배치 계약](../../design/layout-map/cumulative-stress-time-context.md)에 있다.

### Verification

- 전용 iPhone에서 지정 단위 테스트 3개 suite의 29개가 통과했다. 초기 자동 영수증은 XcodeGen이 테스트 시작 뒤 프로젝트 등록을 생성한 변화 때문에 실패로 남겼다. XCTest 로그와 결과 번들에서 실제 컴파일과 테스트 통과를 확인했다.
- 기존 T05의 다섯 기간, 이동, 요약, 추세 토글 검사 1개가 통과했다. 같은 실행에서 새 차트 탭의 실패를 확인하고, 네이티브 시간별 히트 영역과 테스트의 시작 시각 검사를 고쳤다.
- 소스 `04e965cdc45f0733ae2bb2800fa25dae8f7d4756`에서 iPhone 밝게·어둡게, iPad, Duo 접힘·펼침의 지정 T05 검사 5개가 통과했다. 캡처 35장, 앱 접근성 계층, 실행 결과, Duo 활성 패널 확인을 [실제 화면 디자인맵](../../design/phone-design-map/actual/cumulative-stress-time-context-2026-12-13/index.html)에 보관했다.
- 수면 기능을 합친 main과 검증한 소스를 대조했다. T05의 화면·조회·테스트 소스는 동일하다. 테스트 공용 초기화의 변동은 취침 계획 환경설정 세 개를 비우는 데 한정된다. 공용 카탈로그에는 main의 `mg`·`mL` 항목을 수동으로 등록했다.
- 이후 신체 나이 Beta를 포함한 main을 합쳤다. 두 실제 갤러리 링크와 두 쪽의 등록 문자열을 보존하고, 새로 추출된 main 문자열 네 개에는 수동 등록 상태를 지정했다. T05·T27 구현과 지정 검사 소스를 대조하고 실제 화면 35장의 해시를 다시 확인했다.
- 전체 인벤토리 감사의 기존 미등록 경로 10개는 기준과 동일했다. 새 T27 등록, 현재 T05·T27 이미지와 출처, 네 기기별 갤러리 및 기존 링크의 보존을 확인했다.

## Prevention

- 저장 구간, 현재 평가 시각, 별도 센서 측정 시각을 서로 독립된 사실로 검증한다.
- 그래프에서 공백을 선택하는 XCTest는 시간 레이블의 끝 시각과 시작 시각을 혼동하지 않는지 확인한다. 선택 상태와 점수 유무를 함께 읽는다.
- Duo를 전환하면 실행 전과 종료 뒤 활성 패널을 직접 조회한다. 전환 명령 직후의 조회는 이전 패널일 수 있다.

## Lessons Learned

그래프에서 판독한 시간과 실제 터치 영역을 같은 좌표에 두면 점수 공백도 신뢰성 있게 선택할 수 있다. 원자료와 운동은 점수가 없는 시간에도 존재한다. 세 조회의 가용성을 따로 표시하면 공백을 실제 값이나 활동 상태로 해석하는 일을 줄일 수 있다.

## 새 기능 공지 후보

- 기능 ID T05·T27. 버전은 다음 릴리스에서 정한다.
- 안내 문구 “누적 스트레스 점수가 저장된 시간과 겹치는 운동을 한눈에 볼 수 있어요.”
- 시작 경로 Today → 누적 스트레스 → 시간 선택 → 기록 근거. 점수가 비어 있으면 같은 시간대에 확인 가능한 운동과 HRV를 계속 볼 수 있다.
- 캡션과 대체 텍스트가 붙은 [실제 앱 캡처](../../design/phone-design-map/actual/cumulative-stress-time-context-2026-12-13/index.html)를 사용한다.
