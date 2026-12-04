---
tags: [testing, bash, ui-runner, argument-validation, watchdog, simulator-lock]
category: testing
date: 2026-12-04
status: implemented
severity: minor
related_files:
  - scripts/test-ui.sh
  - scripts/test-watch-ui.sh
  - scripts/codex-pipeline.py
  - scripts/tests/test_ui_test_runner.py
related_solutions:
  - 2026-12-04-build-option-values.md
  - 2026-10-22-codex-ui-test-bounded-execution.md
---

# UI 테스트 실행 전에 옵션 값 검사

## Problem

`scripts/test-ui.sh --dry-run --test-plan ''`은 명시된 계획이 빈 값이어도 `DUNEUITests-Full` 실행 명령을 출력하며 성공했다. 값 옵션에 다음 플래그가 이어지면 해당 플래그가 값으로 소비됐다. Watch 실행기는 별도 argv 스캔으로 watchdog을 시작하고 잠금을 획득한 뒤에 옵션을 해석했다.

## Solution

iPhone과 Watch에서 값 옵션을 만났을 때 인자 없음, 빈 문자열, 대시로 시작하는 값을 검사한다. 이 입력에서는 옵션을 stderr에 표시하고 종료 코드 2를 반환한다. 로그 이름이 대시로 시작하면 `./-test results/run.log`처럼 경로를 명시할 수 있다.

Watch는 실제 파싱에서 선택된 로그 파일과 smoke 또는 집중 실행 여부를 watchdog에 넘긴다. watchdog과 저장소 잠금은 보존한 원본 인자를 다음 호출에 전달한다. 소유 시뮬레이터 정리는 전체 인자 검사를 통과하고 잠금을 확보한 다음 실행한다. iPhone의 수동 기기 인자 형식 검사는 watchdog보다 먼저 수행한다. 잠금 실패 감사에는 검토한 iPhone 소스 묶음의 해시를 등록했다.

## Prevention

누락, 빈 값, 단일 대시, 다음 옵션을 실제 셸 진입점에 넘겨 종료 상태와 외부 명령 미호출을 함께 확인한다. 정상 경로에서는 로그 이름, 기본 및 집중 실행 제한, 환경 override, watchdog과 잠금의 원본 argv를 확인한다.

```sh
python3 -B -m unittest -v scripts.tests.test_ui_test_runner.RunnerOptionValueTests
python3 -B -m unittest scripts.tests.test_codex_pipeline.PipelineTests.test_genuine_prestart_lock_is_audited_non_success_without_history_mutation
```

## Lessons Learned

watchdog의 입력은 실제 파서 결과에서 가져와야 테스트 실행과 watchdog이 같은 로그를 관찰한다. 옵션 오류를 탐지하는 위치를 바꾸면 종료 코드와 함께 잠금·정리 작업이 시작되는 경계도 검증해야 한다.

## Verification

수정 전 실패 사례 37건을 기록했다. 최종 범위에는 두 실행기의 정상·실패 경로 및 잠금 감사 계약, Bash 구문 검사, iPhone dry-run이 포함된다. 검증은 도구 shim으로 실행했다.
