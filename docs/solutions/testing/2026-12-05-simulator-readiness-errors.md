---
tags: [ci, watchos, simulator, readiness, subprocess, stderr]
category: testing
date: 2026-12-05
severity: minor
status: implemented
related_files: [scripts/lib/verify-simulator-ready.py, scripts/tests/test_simulator_readiness.py, scripts/test-unit.sh]
related_solutions: [2026-12-05-destination-fields.md, 2026-11-15-ci-model-evaluations-and-watch-readiness.md]
---

# Watch 시뮬레이터 준비 확인의 실패 원인 남기기

## Problem

Watch 단위 테스트의 `--build-before-boot` 경로는 부팅 직후 `simctl`과 `xcodebuild -showdestinations`를 조회한다. HAL에서 CoreSimulator 연결이 거부됐을 때 준비 확인 스크립트는 실패한 명령과 종료 코드만 표시했다. Python이 캡처한 stderr에는 연결 오류가 있었지만 예외 문자열에 포함되지 않았다. 실행 파일이 없으면 표준 실패 메시지 대신 traceback이 나왔다.

## Solution

`verify-simulator-ready.py`의 CLI 오류 처리에서 실패한 명령의 stderr를 진단에 추가한다. 타임아웃의 바이트 출력은 대체 문자로 디코딩한다. 터미널 제어 문자를 이스케이프한 뒤 마지막 2,000자를 남기며 각 행에 접두사를 붙인다. 실행 파일을 시작할 수 없으면 다른 준비 실패와 같은 메시지 형식과 종료 코드 2를 사용한다. 하위 명령의 30초 제한, 정상 준비 JSON, 장치 판정 기준은 유지한다.

## Prevention

다음 계약 테스트는 장치 목록, 런타임 목록, Xcode 대상 목록의 조회 실패를 각각 실행한다. 타임아웃, 실행 파일 누락, 긴 stderr, 제어 문자, stderr가 없을 때의 실패, 성공 JSON도 확인한다.

```sh
python3 -B -m unittest -v scripts.tests.test_simulator_readiness
```

## Lessons Learned

실패한 subprocess의 예외에서 종료 코드와 stderr를 각각 확인해야 한다. Python 3.9의 `TimeoutExpired.stderr`는 텍스트 모드에서도 바이트일 수 있다. HAL에서 연결 실패를 다시 실행해 새 메시지에 CoreSimulator의 원인이 남는 것을 확인했다. [Python subprocess 문서](https://docs.python.org/3.9/library/subprocess.html#subprocess.TimeoutExpired.stderr)
