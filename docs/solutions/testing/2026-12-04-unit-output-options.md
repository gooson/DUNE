---
tags: [testing, bash, unit-runner, argument-validation, result-bundle, logs]
category: testing
date: 2026-12-04
status: implemented
severity: minor
related_files:
  - scripts/test-unit.sh
  - scripts/tests/test_unit_test_runner.py
related_solutions:
  - 2026-12-04-build-option-values.md
  - 2026-12-04-ui-option-values.md
---

# 단위 테스트의 잘못된 출력 경로를 실행 전에 거부

## Problem

`bash scripts/test-unit.sh --dry-run --ios-only --result-bundle-path -q`는 종료 코드 0과 함께 `xcodebuild ... -resultBundlePath -q`를 출력했다. `--log-file -q`도 명령을 생성했다. 두 옵션의 경로 검사가 `--` 접두사만 막아서 `-`와 `-q`가 통과했다. `--dry-run` 없이 실행한 fixture에서는 잘못된 인수가 시뮬레이터 잠금 호출까지 도달했다.

## Solution

`scripts/test-unit.sh`의 `--log-file`과 `--result-bundle-path`는 값이 없거나 비어 있거나 대시로 시작하면 옵션별 오류와 종료 코드 2를 반환한다. 대시로 시작하는 파일 이름은 `./-unit results.xcresult`처럼 경로를 명시한다. 공백은 셸에서 인수 전체를 인용해 전달한다.

## Prevention

실제 진입점에서 누락, 빈 문자열, `-`, `-q`, 다음 옵션을 확인한다. 시뮬레이터 잠금을 모의 호출로 대체하면 해당 호출의 도달 여부와 코드 2를 함께 검증할 수 있다. 정상 사례는 실제 스트리밍 모의 로그와 `xcodebuild`의 인수 배열을 확인한다.

```bash
python3 -B -m unittest -v scripts.tests.test_unit_test_runner
bash -n scripts/test-unit.sh
```

## Lessons Learned

긴 옵션 접두사만 검사하면 짧은 옵션이 경로로 소비될 수 있다. 경로의 시작을 파싱 시점에 검사하면 모호한 인수가 비용이 큰 검증 단계로 전달되는 것을 막을 수 있다.

## Verification

수정 전 실패한 하위 사례는 두 플랫폼에서 8개였다. 최종 단위 테스트 실행기 계약 38개에는 잘못된 인수 20개와 iOS·Watch 정상 경로가 포함된다. 로컬 검증에는 모의 외부 도구를 사용했다.
