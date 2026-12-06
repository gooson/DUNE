---
tags: [watchos, simulator, readiness, simctl, json, ci]
category: testing
status: implemented
date: 2026-12-06
severity: minor
related_files: [scripts/lib/verify-simulator-ready.py, scripts/tests/test_simulator_readiness.py, scripts/test-unit.sh]
related_solutions: [2026-12-05-simulator-readiness-errors, 2026-12-05-destination-fields]
---

# Watch 준비 검사에서 잘못된 CoreSimulator 목록 진단

## Problem

Watch 단위 테스트의 build-before-boot 흐름은 Xcode 테스트를 시작하기 전에 simctl의 기기와 런타임 목록을 읽는다. JSON 파싱에 성공한 뒤 바로 객체 메서드를 호출해 일부 비정상 구조가 traceback으로 종료됐다. 예를 들어 `{"devices": null}`과 `{"runtimes": [null]}`에는 기기 또는 런타임 객체가 없다.

## Solution

`verify-simulator-ready.py`에서 최상위 응답 객체, 기기별 목록을 담는 `devices` 객체, 기기·런타임 목록 배열과 각 항목의 객체 형식을 확인한다. 형식 오류는 필드와 필요한 경우 배열 인덱스를 담은 한 줄을 stderr에 출력하며 종료 코드 2를 반환한다. 유효한 입력은 기존 기기 식별자, 부팅, 가용성, 런타임, Xcode 목적지 검사를 거쳐 동일한 준비 JSON을 출력한다.

## Prevention

목록 명령을 흉내 내는 기존 CLI 계약에서 잘못된 구조 9가지의 stderr, stdout, 종료 코드를 고정한다. 동일한 테스트 모듈에서 정상 준비 JSON도 검증한다.

```sh
python3 -B -m unittest -v scripts.tests.test_simulator_readiness
scripts/test-unit.sh --watch-only --build-before-boot --no-regen --dry-run
```

## Lessons Learned

외부 명령의 종료 상태, JSON 구문, 파싱된 데이터의 구조는 각각 검사할 수 있다. 구조 오류에는 입력 전체 대신 예상 형식과 어느 컬렉션에서 오류가 났는지 기록한다.
