---
tags: [codex-check, json, verification-receipts, diagnostics]
date: 2026-12-05
category: testing
severity: minor
status: implemented
related_files: [scripts/codex-check.py, scripts/tests/test-codex-check.py]
related_solutions: [docs/solutions/testing/2026-12-05-pipeline-report-receipts.md]
---

# 검증 기록의 JSON 형식이 잘못된 경우

## 문제

`codex-check.py check`에서 배열, null, 문자열, 숫자, 불리언을 담은 기록을 읽으면 JSON 파싱은 성공하지만 필드 조회에서 traceback이 발생했다.

## 해결

`scripts/codex-check.py`는 파싱한 값이 JSON 객체인지 확인한 뒤 기록의 필드를 검사한다. 객체가 아니면 기존 무효 기록 처리에서 `receipt invalid: verification receipt must be a JSON object`를 stderr에 쓰고 종료 코드 1을 반환한다. 기록 내용과 검증 로그는 보존된다.

## 재발 방지

임시 Git 저장소에서 검증 명령을 실행한 뒤 기록을 다섯 가지 잘못된 형식으로 교체한다. 각 조회의 종료 상태와 진단, 파일 바이트를 확인한다. 원래 기록을 복원한 뒤 재사용도 확인한다.

```sh
python3 -B scripts/tests/test-codex-check.py CodexCheckTests.test_non_object_receipt_is_reported_invalid
```

## 교훈

JSON 파싱에 성공한 뒤에도 읽는 코드가 기대하는 최상위 형식을 확인해야 한다. 기존 무효 처리 경로를 재사용하면 호출자는 같은 종료 계약으로 다시 검증할지 판단할 수 있다.
