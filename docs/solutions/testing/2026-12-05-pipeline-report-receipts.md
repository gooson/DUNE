---
tags: [codex-pipeline, receipts, partial-report, verification]
category: testing
date: 2026-12-05
severity: important
status: implemented
related_files: [scripts/codex-pipeline.py, scripts/tests/test_codex_pipeline.py]
related_solutions: [docs/solutions/testing/2026-12-04-pipeline-phase-evidence.md]
---

# 파이프라인 영수증 일부가 손상된 경우 증거 조회

## 문제

검증 JSON 하나를 읽다가 오류가 나면 `report`와 `status`가 표준 출력에 결과를 쓰기 전에 종료했다. 원인은 영수증마다 수행하던 읽기·검증을 명령 전체의 예외 처리에 맡긴 데 있었다. ID를 지정해도 전체 파일을 먼저 읽었으므로 관련 없는 손상 파일이 대상 조회를 막을 수 있었다.

## 해결

`report`와 인자 없는 `status`는 읽을 수 있는 `checks` 및 `phases`를 JSON으로 출력한다. 읽기 또는 검사 중 오류가 발생한 영수증은 `invalid_receipts`에서 파일명과 사유를 확인할 수 있다. 이 배열이 있으면 종료 코드는 1이다. 모든 영수증을 읽을 수 있으면 기존 두 필드만 출력한다.

`status <ID>`는 해당 ID의 해시로 이름을 만든 체크·단계 파일을 직접 찾는다. 해당 단계가 다른 체크를 증거로 참조하면 기존 검증 절차에서 그 체크를 확인한다. 증거가 바뀐 단계의 `stale` 상태와 기존 `invalid-audit` 상태는 종전 계약을 따른다. 조회는 영수증을 수정하지 않는다.

## 재발 방지

임시 Git 저장소에서 정상 검증과 단계를 만든 뒤 잘린 JSON 및 필드가 빠진 영수증을 함께 둔다. 전체 조회에 정상 항목과 문제 파일이 모두 표시되는지, 단일 ID 조회가 관련 없는 손상 파일을 읽지 않는지, 손상된 체크로 단계가 승인되지 않는지 확인한다.

```sh
python3 -B -m unittest -v \
  scripts.tests.test_codex_pipeline.PipelineTests.test_report_retains_valid_results_when_other_receipts_are_invalid \
  scripts.tests.test_codex_pipeline.PipelineTests.test_status_reads_only_receipts_for_requested_id \
  scripts.tests.test_codex_pipeline.PipelineTests.test_status_accepts_an_explicit_empty_id
```

## 교훈

진단용 목록은 읽을 수 있는 증거를 보여주면서 부분 실패를 종료 상태로 전달할 수 있다. 검증 승인에는 조회 결과와 별도로 해당 체크의 로그·입력·소스 일치 검사가 필요하다.
