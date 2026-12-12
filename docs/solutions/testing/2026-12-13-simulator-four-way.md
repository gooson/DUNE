---
tags: [simulator-lock, git-worktree, concurrency, codex-pipeline, ci]
category: testing
date: 2026-12-13
severity: important
related_files:
  - scripts/lib/simulator-test-lock.py
  - scripts/codex-pipeline.py
  - .codex/ui-execution.md
  - .codex/token-efficiency.md
related_solutions:
  - 2026-12-05-simulator-lock-paths.md
  - 2026-12-03-current-simulator-lock-audit-profile.md
---

# 전용 시뮬레이터 네 개의 병행 실행

## Problem

전용 시뮬레이터를 보유한 Git 워크트리도 기본 저장소 단독 잠금을 공유했다. GymKit의 최종 검사는 잠금 대기 60초와 180초로 종료됐고, 새소식 검사도 대상 앱을 열기 전에 중단됐다. 12월 12–13일 감사에서는 16개 세션에 구조화된 잠금 응답 58건과, 동일 실행 상태가 이어진 대기 응답 391건을 확인했다. 동시에 Ship에 들어간 두 PR에서 공유 파일이 충돌해 CI가 다시 실행된 사례도 있었다.

## Solution

명시적으로 격리한 병행 runner는 워크트리 단독 잠금, 네 슬롯 중 한 개, 저장소 공유 잠금을 순서대로 얻는다. 한 워크트리에는 한 개만 들어가며, 다섯째는 저장소 잠금을 얻기 전에 슬롯을 기다린다. 기본 실행기와 저장소 전체 정리는 기존 저장소 단독 잠금을 사용한다. 잠금은 파일 descriptor의 수명에 따라 해제된다. iOS·Watch·unit 진입점, deadline, Duo 및 simulator registry 하위 프로세스는 관련 descriptor를 이어받는다.

검증 기록은 잠금 대기 단계와 runner 진입 시점의 경과를 같은 시도에서 확인한다. 시작 출력이 끊겨도 실행되지 않은 시도는 종료 상태를 기록한다. 잠금 대기 감사는 실제 실행 전 실패라는 증거와 profile을 계속 요구한다.

## Prevention

각 워크트리에서 전용 UDID, DerivedData, 로그·결과 경로가 서로 분리됐는지 확인한다. 슬롯 도입 전의 병행 runner가 남아 있다면 먼저 해당 실행이 끝날 때까지 기다린다. 승인된 병행 실행마다 원래 표준 명령에 범위 환경 변수를 지정한다. 다음은 해당 셀렉터와 실제 기기 조건을 확인한 다음 사용할 수 있는 예시다.

```sh
DUNE_SIM_TEST_LOCK_SCOPE=worktree DUNE_UI_TEST_WALL_TIMEOUT=1200 \
  python3 scripts/codex-pipeline.py run gymkit-iphone \
  --context owned-iphone-ftms-fixture --scope ios-ui --timeout 1260 -- \
  scripts/test-ui.sh --no-regen \
  --only-testing DUNEUITests/FitnessMachineUITests/testWorkoutMenuEquipmentConnectsAndShowsLiveFloorsAfterReconnect
```

원래 실행 도구를 이어받을 수 없는 경우, 명령이 표시한 정확한 로그 파일명을 인계하고 `follow <검증 ID> --attempt <로그 파일명>`을 사용한다. 종료까지 중복 runner를 만들지 않는다. 변경 후 검증 결과를 재사용할 때는 소스와 환경이 맞는지 기존 receipt로 확인한다. [검증 인계와 원격 조회](../../../.codex/token-efficiency.md#pipeline-상태와-중복-실행-방지)

동시에 준비된 PR의 변경 파일을 조회하고 실제 head 커밋으로 가상 병합한다. 같은 경로가 없어도 파일과 디렉터리 이름이 겹칠 수 있다. 충돌이 있는 경우 먼저 합칠 PR을 정한 뒤 최신 base에서 다음 PR을 재검증한다. 필요한 승인과 최종 head CI는 계속 확인한다. [PR 통합 기록](../../../.codex/token-efficiency.md#병행-pr의-통합과-원격-조회)

## Lessons learned

공유 잠금인 동안 슬롯을 기다리면 대기자도 저장소 전체 실행을 막는다. 슬롯을 먼저 확보하면 앱 실행 전 대기 시간을 따로 관찰할 수 있다. 상속된 FD의 잠금 모드는 검증이 실패하더라도 부모와 공유되므로, 모든 FD와 모드를 대조한 뒤 잠금을 확인한다.

임시 Git 워크트리와 실제 프로세스로 동시 네 개, 다섯째 대기와 재개, 단독 실행의 배타성, 기존 실행기의 기기 접근 전 차단, 시도 인계와 Git 충돌 판정을 확인했다. 실제 시뮬레이터 네 개의 부하와 작업 시간당 재조회 절감률은 운영 표본에서 별도로 측정한다.
