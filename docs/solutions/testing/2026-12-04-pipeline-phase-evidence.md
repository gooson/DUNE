---
tags: [codex-pipeline, check-receipt, evidence, stale-phase, verification]
date: 2026-12-04
category: testing
status: implemented
related_files: [scripts/codex-pipeline.py, scripts/tests/test_codex_pipeline.py]
related_solutions: [docs/solutions/testing/2026-12-04-pipeline-finite-timeout.md]
---

# 단계 완료 판정을 검증 실행에 연결

## 문제

같은 검증 ID를 새 변경에서 다시 실행하면, 과거 단계 완료 판정이 새로운 검증을 받아들였다. 임시 Git 저장소에서 검증 및 단계 완료 기록을 만든 뒤 소스를 수정하면 판정이 `stale`이 됐다. 같은 ID와 인자로 검증만 다시 실행하면 기존 단계가 `passed`로 돌아왔다.

## 해결

`phase … passed --evidence …`는 현재 검증 실행의 고유 로그 이름을 저장한다. `status`와 `report`는 이전과 같이 체크 입력·로그 해시·저장소 fingerprint를 검사하고, 현재 검증이 단계에 연결된 실행인지 확인한다. 새 검증이 성공해도 이전 단계는 `stale`이다. 새 결과를 확인한 뒤 단계 완료를 다시 기록하면 `passed`로 돌아온다.

로그 이름을 저장하기 전에 생성된 단계 기록은 이미 보존된 검증 종료 시각과 단계 판정 시각으로 확인한다. 이 호환 경로는 당시 시스템 시각의 순서를 사용한다. 시각이 없거나 판정 시각 뒤에 검증이 완료된 경우 단계 완료를 다시 기록해야 한다.

## 재발 방지

다음 계약은 실제 CLI에서 소스 변경, 같은 검증 재실행, 단계 완료 재기록을 실행한다. 이전 형식의 정상 기록을 읽고, 이후에 완료한 재검증으로 단계가 자동 승인되지 않는지도 확인한다.

```sh
python3 -B -m unittest -v \
  scripts.tests.test_codex_pipeline.PipelineTests.test_phase_stays_stale_until_the_new_check_is_explicitly_accepted \
  scripts.tests.test_codex_pipeline.PipelineTests.test_legacy_phase_accepts_only_a_check_that_precedes_the_decision
```

## 교훈

검증 ID와 인자는 어떤 검증을 돌릴지 지정한다. 단계 판정은 작업자가 확인한 개별 실행에 연결해야 한다.
