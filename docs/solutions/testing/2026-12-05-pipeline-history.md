---
tags: [codex-pipeline, check-history, receipt, process-guard]
category: testing
date: 2026-12-05
severity: important
status: implemented
related_files: [scripts/codex-pipeline.py, scripts/tests/test_codex_pipeline.py]
related_solutions: [docs/solutions/testing/2026-12-05-invalid-check-receipt.md, docs/solutions/testing/2026-12-05-pipeline-report-receipts.md]
---

# 손상된 파이프라인 실행 기록의 사전 검사

## 문제

`codex-pipeline.py run`은 이전 검증 프로세스가 남아 있는지 확인할 때 JSON 객체 안의 `attempts` 형식을 가정했다. `null`이나 알 수 없는 상태는 검사에서 지나갔고, 배열 끝에 `null`이 있으면 traceback으로 종료했다.

## 해결

실행과 잠금 감사 전에 검증 기록의 시도 목록이 비어 있지 않은 배열이며 각 항목이 알려진 상태를 갖는 객체인지 검사한다. 실패하면 `pipeline invalid: check-…json: …` 진단과 종료 코드 1을 반환한다. 진단에 나온 파일과 기존 로그를 보존하며 새 명령을 시작하지 않는다. 정상 기록의 진행 중인 프로세스 확인과 복구는 기존 절차를 따른다.

| 파일 | 역할 |
| --- | --- |
| `scripts/codex-pipeline.py` | 실행 전 검사와 증거 조회에 같은 상태 검증 사용 |
| `scripts/tests/test_codex_pipeline.py` | 손상된 기록, 실행 거부, 복원 후 정상 실행 확인 |

## 재발 방지

아래 계약은 임시 Git 저장소에서 다섯 가지 손상을 재현한다. 기록과 로그가 그대로 남고 새 명령이 실행되지 않는지 확인한 뒤 원래 기록을 복원한다.

```sh
python3 -B -m unittest scripts.tests.test_codex_pipeline.PipelineTests.test_run_rejects_invalid_existing_check_history_before_launch
```

실제 워크트리에서 오류를 받으면 진단에 나온 파일과 로그를 보존하고 `codex-pipeline.py report`로 확인한다. 유효한 이전 기록과 실행 상태를 확인할 수 있을 때만 복원한다.

## 교훈

이전 작업의 종료를 근거로 다음 작업을 승인하는 검사는 JSON 파싱 이후에도 상태를 명시적으로 검증해야 한다. 같은 검사 함수를 보고와 실행에 사용하면 양쪽이 동일한 상태 값을 해석한다.
