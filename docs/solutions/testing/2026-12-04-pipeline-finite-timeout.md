---
tags: [codex-pipeline, python, timeout, nan, infinity, verification]
category: testing
date: 2026-12-04
status: implemented
severity: important
related_files: [scripts/codex-pipeline.py, scripts/tests/test_codex_pipeline.py]
related_solutions: [docs/solutions/architecture/2026-10-05-codex-context-snapshot.md]
---

# 검증 실행 제한 시간의 유한성 검사

## 문제

`codex-pipeline.py run`의 `--timeout`은 Python 실수로 변환된다. 기존의 양수 검사만으로는 `nan`, 양의 무한대, 무한대로 변환되는 `1e999`를 거부하지 못했다. 격리한 Git 저장소에서 각 값을 주었을 때 0.35초 명령이 실행되어 성공 기록을 남겼다. 같은 명령은 0.05초 제한에서 중단됐다. [Python float](https://docs.python.org/3.9/library/functions.html#float)

## 해결

`scripts/codex-pipeline.py`는 명시한 시간이 유한한 양수인지 `run_check` 호출 전에 검사한다. 잘못된 입력은 종료 코드 1과 `timeout must be positive and finite`를 반환한다. 하위 명령을 시작하거나 실행 기록·로그를 만들지 않는다. 옵션 생략과 양의 소수 초 사용은 계속 지원한다. [Python math.isfinite](https://docs.python.org/3.9/library/math.html#math.isfinite)

## 재발 방지

숫자 인자가 제한 시간이나 간격에 쓰이면 변환 후 유한성과 허용 범위를 모두 확인한다. 아래 계약은 비유한 값과 0·음수에서 자식의 표식 파일, 실행 기록, 로그가 생성되지 않는지 실제 CLI에서 확인한다.

```sh
python3 -B -m unittest -v scripts.tests.test_codex_pipeline.PipelineTests.test_invalid_timeout_rejects_command_before_start
```

기존의 소수 초 중단 및 잔류 자식 정리 계약은 `scripts.tests.test_codex_pipeline`에 있다.

## 교훈

실수 변환에 성공해도 유효한 시간 값인지는 별도로 확인해야 한다. 실행 준비 전에 입력을 검사하면 재시도 횟수와 검증 기록이 보존된다.
