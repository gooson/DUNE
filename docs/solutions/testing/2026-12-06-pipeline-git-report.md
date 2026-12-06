---
tags: [codex-pipeline, git, verification-receipts, partial-report, fingerprint]
date: 2026-12-06
category: testing
severity: important
status: implemented
related_files: [scripts/codex-pipeline.py, scripts/tests/test_codex_pipeline.py]
related_solutions: [docs/solutions/testing/2026-12-05-pipeline-report-receipts.md, docs/solutions/testing/2026-12-06-check-git-errors.md]
---

# Git 조회 실패 시 파이프라인 보고서 유지

## 문제

성공 체크의 영수증이나 해당 체크를 참조하는 통과 단계를 조회하면 현재 워크트리의 fingerprint를 다시 계산한다. HEAD가 아직 커밋이 없는 브랜치를 가리켜 Git 조회가 실패하면, 그 예외가 영수증 단위 처리를 벗어났다. `report`와 `status`는 JSON을 출력하기 전에 종료했고, 이미 저장된 독립 실패 기록도 볼 수 없었다.

## 해결

`report_state()`는 Git 하위 프로세스 오류를 기존 `invalid_receipts`에 파일명과 원인으로 기록하고, 읽을 수 있는 영수증을 함께 반환한다. JSON을 출력한 뒤 종료 코드 1로 부분 실패를 알린다. 같은 fingerprint 모드에서 발생한 Git 오류는 해당 보고서를 만드는 동안 한 번만 조회하고, 영향을 받은 영수증에는 각각 기록한다.

| 파일 | 확인한 변경 |
|---|---|
| scripts/codex-pipeline.py | 영수증별 오류 기록, 보고서 단위 fingerprint 오류 재사용 |
| scripts/tests/test_codex_pipeline.py | 실제 Git 오류와 복구, 조회 횟수, 영수증 보존 검증 |

## 재발 방지

임시 저장소에서 HEAD를 미생성 브랜치로 바꿔 전체 및 ID별 조회를 확인한다. HEAD를 복구한 뒤 정상 보고서와 영수증 파일이 기존과 일치하는지 비교한다. 성공 체크와 종속 단계를 함께 조회할 때는 같은 모드에서 실패한 fingerprint가 한 번만 실행되는지 확인한다.

```sh
python3 -B -m unittest -v \
  scripts.tests.test_codex_pipeline.PipelineTests.test_report_retains_readable_receipts_when_git_validation_fails \
  scripts.tests.test_codex_pipeline.PipelineTests.test_report_caches_fingerprint_and_log_hash
```

## 교훈

부분 조회에서는 공용 의존성의 실패를 한 번 확인하고, 그 영향을 받은 개별 결과에 실패를 기록하면 원인을 잃지 않으면서 독립적인 결과를 보존할 수 있다.
