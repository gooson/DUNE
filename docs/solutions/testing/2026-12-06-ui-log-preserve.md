---
tags: [ui-testing, xctest, result-json, file-identity, log-preservation]
category: testing
date: 2026-12-06
severity: important
status: implemented
related_files:
  - scripts/lib/verify-ui-test-log.py
  - scripts/tests/test_ui_test_runner.py
related_solutions:
  - docs/solutions/testing/2026-12-04-ui-log-records.md
---

# UI 테스트 영수증 생성 시 원본 로그 보존

## Problem

공용 검증기에 동일한 `--log`와 `--result-json`을 전달하면 성공 로그가 JSON으로 바뀌었다. 임시 파일을 사용한 원자적 저장은 중간 쓰기를 방지하지만 목적지가 원본인지 확인하지 않는다.

## Solution

`verify-ui-test-log.py`는 파일이 존재하면 `Path.samefile`로 동일 파일을 검사한다. 파일이 없으면 해석한 경로를 비교한다. 충돌 시 종료 코드 1을 반환하고 영수증을 쓰지 않는다. iOS와 Watch 실행기는 둘 다 여전히 `<log>.result.json`에 결과를 저장한다.

## Prevention

다음 계약은 원본과 목적지가 같거나 링크를 통해 같은 파일을 가리키는 경우의 실패, 원본 바이트 보존, 별도 경로의 성공·실패 영수증을 확인한다.

```sh
python3 -B -m unittest scripts.tests.test_ui_test_runner.LogVerifierTests
```

## Lessons Learned

쓰기 자체가 원자적이어도 목적지 선택이 잘못되면 입력을 교체할 수 있다. 경로 표기가 달라도 같은 파일을 참조할 수 있으므로 기존 파일의 동일성은 파일시스템에서 조회한다.
