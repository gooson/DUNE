---
topic: simulator-four-way
date: 2026-12-13
status: implemented
confidence: high
related_solutions:
  - ../solutions/testing/2026-12-05-simulator-lock-paths.md
  - ../solutions/testing/2026-12-03-current-simulator-lock-audit-profile.md
related_brainstorms: []
---

# 시뮬레이터 4개 병행과 세션 대기 개선

## Context

세션 감사에서 16개 DUNE 세션에 공용 잠금 응답 58건, 실행 중 응답의 동일 상태 재조회 391건을 확인했다. 문자열 카탈로그와 실제 디자인맵이 겹친 PR은 통합과 CI를 반복했다. 원격 작업 기준은 805d7c87c1b6dc58f1a9ad6b95fc72be04cc1671이다.

## Requirements

- 명시적으로 선택한 격리 실행은 저장소당 최대 4개로 제한한다. 한 워크트리에서는 한 번에 하나만 실행한다. 저장소 전체 잠금이 필요한 기존 작업과 기본 CI는 단독 잠금을 유지한다.
- 잠금 대기와 runner 진입, pipeline 종료를 기존 검증 ID로 관찰한다. 종료까지 한 번 이어서 기다릴 수 있어야 한다.
- 함께 통합하는 PR head 사이에서 가상 병합으로 실제 충돌을 확인하고 충돌하는 PR만 최종 순서를 조율한다. 원격 읽기를 합치고 권한 심사와 기존 검증 계약을 유지한다.

## Approach

워크트리 단독 잠금, 고정된 네 슬롯 중 하나의 단독 잠금, 저장소 파일의 공유 잠금을 순서대로 확보한다. 저장소 전체 작업은 기존 파일에서 단독 잠금을 사용한다. 슬롯 회수는 자식 명령이 보유한 FD 생명주기를 따른다.

Pipeline은 시도별 잠금 상태 파일과 기존 원자적 receipt를 사용한다. follow는 같은 시도에서 상태가 바뀌었을 때만 출력한다. 상태 파일은 관찰용이며 기존 check가 현재 소스와 검증 증거를 대조한다.

## Affected files

| 파일 | 변경 |
| --- | --- |
| scripts/lib/simulator-test-lock.py | 네 슬롯, 공유·단독 잠금, 대기 상태 |
| scripts/lib/command-deadline.py, scripts/lib/worktree-simulator-registry.py, scripts/duo-visual-audit.py | 상속된 슬롯 FD 보존 |
| scripts/codex-pipeline.py | 상태 파일 전달, 단일 시도 follow, 기존 잠금 실패 감사 호환 |
| scripts/tests/ | 실제 프로세스와 임시 Git 워크트리로 경합 및 결과 확인 |
| .codex/skill-compat.md, .codex/ui-execution.md, .codex/token-efficiency.md | 병행 실행, 증거 인계, PR 충돌 및 원격 조회 지침 |

## Implementation and verification

1. 다섯 linked checkout을 fixture로 실행한다. 네 runner가 열리고 다섯째가 대기하며 하나가 끝나면 같은 대기 실행이 진행되는지 확인한다.
2. 저장소 전체 작업과 병행 실행이 서로 막고, 같은 워크트리의 경합과 잘못된 FD가 차단되는지 확인한다. 저장소 모드의 잠금 파일 경로를 유지한다.
3. 자식에 상속된 슬롯 FD와 timeout 뒤 반환을 검증한다. 병행 실행에도 watchdog의 전체 한도를 적용하고 잠금 대기 시간을 시작 전에 따로 지정한다.
4. pipeline fixture에서 대기, runner 시작, 성공·실패·시간 초과를 확인한다. 한 번의 follow로 끝까지 따라간다. 기존 iOS pre-start 감사 로그와 현재 소스 profile도 함께 검증한다.
5. 가상 병합의 충돌·정상·판정 오류를 임시 저장소로 확인하고 실제 Ship에서 PR base와 head를 확인한다. 앱 소스·CI·기기 선택 경로를 바꾸지 않으므로 앱 검증 대신 실행기 통합 계약을 사용한다.

## Risks and rollout

기존에 시작된 worktree 실행은 새 슬롯을 사용하지 않는다. 새 방식은 그 실행이 종료된 후 사용한다. 병행 실행마다 전용 UDID, DerivedData, 로그를 확인한다. 4개 허용은 처리량 실측과 구분한다. 기존 세션 절감 실험의 성공 조건인 실행 시간당 동일 상태 조회 50% 감소와 종료·실패 누락 0건을 후속 표본에 적용한다.
