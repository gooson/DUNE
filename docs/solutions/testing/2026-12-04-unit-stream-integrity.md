---
tags: [bash, unit-tests, tee, pipestatus, log-integrity, exit-code]
category: testing
date: 2026-12-04
status: implemented
severity: important
related_files: [scripts/test-unit.sh, scripts/tests/test_unit_test_runner.py, .github/workflows/test-unit.yml]
related_solutions: [2026-12-01-unit-ci-runner-paths.md]
---

# 단위 테스트 스트림 오류를 실패로 처리

## Problem

`scripts/test-unit.sh --stream-log`는 xcodebuild의 종료 코드만 확인했다. iOS와 Watch에서 테스트 통과 줄을 파일에 기록한 뒤 tee가 실패해도 스크립트가 성공할 수 있었다. 두 프로세스가 모두 실패할 때 파일을 열지 못한 tee는 이전 로그를 그대로 남길 수 있다. 재현에서 이전 실행의 테스트 123건과 오류 한 건이 현재 실패의 요약에 들어갔다.

## Solution

xcodebuild와 tee의 `PIPESTATUS`를 파이프 바로 다음에 저장한다. tee가 실패하면 두 종료 코드와 경로를 기록하고 파일 요약 전에 종료한다. xcodebuild가 실패했으면 그 종료 코드를 전달하고, 성공했으면 tee의 종료 코드를 전달한다.

| xcodebuild | tee | 결과 |
| --- | --- | --- |
| 0 | 0 | 정상 로그를 검사해 통과 여부를 결정 |
| 0 | 74 | 로그 오류를 기록하고 74 반환 |
| 65 | 74 | 두 오류 코드를 기록하고 65 반환 |

## Prevention

```sh
python3 -B -m unittest -v scripts.tests.test_unit_test_runner
```

이 계약은 모의 xcodebuild와 tee를 통해 iOS·Watch 진입점, tee의 기록 후 실패, 기존 파일을 건드리지 못한 실패, 정상 기록을 검증한다. Unit Tests CI에서는 기존 iOS·Watch 작업으로 정상 실행 경로를 검증한다.

## Lessons Learned

파이프의 오른쪽 명령이 실패하면 완전해 보이는 통과 줄도 증거로 쓸 수 없다. `PIPESTATUS`를 곧바로 복사하면 기존 호출자가 쓰는 xcodebuild 종료 코드와 로그 저장 실패를 모두 보존할 수 있다.
